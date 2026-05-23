#!/usr/bin/env bash
# Create Grafana teams, optional dev viewer user, and folder ACLs (Production / Development / Infrastructure).
#
# Run after dashboards are provisioned (folders exist). Idempotent.
#
# Usage (from k8s-master / cicd with KUBECONFIG, or any host that reaches Grafana):
#   export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
#   bash scripts/grafana-bootstrap-teams-rbac.sh
#
# Or with explicit credentials:
#   GRAFANA_URL=https://grafana.wp.cloud-ip.cc \
#   GRAFANA_USER=admin GRAFANA_PASSWORD='...' \
#   bash scripts/grafana-bootstrap-teams-rbac.sh
#
# Optional dev login (Viewer org role, Development folder only via team ACL):
#   DEV_GRAFANA_USER=dev-monitor DEV_GRAFANA_PASSWORD='...' \
#   bash scripts/grafana-bootstrap-teams-rbac.sh
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GRAFANA_URL="${GRAFANA_URL:-https://grafana.wp.cloud-ip.cc}"
GRAFANA_USER="${GRAFANA_USER:-admin}"
GRAFANA_PASSWORD="${GRAFANA_PASSWORD:-}"

TEAM_PRODUCTION="${TEAM_PRODUCTION:-production-operators}"
TEAM_DEVELOPMENT="${TEAM_DEVELOPMENT:-development-operators}"

# Grafana folder permission: 1=View, 2=Edit, 4=Admin
PERM_VIEW=1

log() { printf '%s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

load_admin_password() {
  if [[ -n "${GRAFANA_PASSWORD}" ]]; then
    return 0
  fi
  if ! command -v kubectl >/dev/null 2>&1; then
    die "Set GRAFANA_PASSWORD or configure kubectl to read secret monitoring/grafana-admin"
  fi
  GRAFANA_PASSWORD="$(
    kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' 2>/dev/null | base64 -d
  )" || true
  [[ -n "${GRAFANA_PASSWORD}" ]] || die "Could not read grafana-admin secret; export GRAFANA_PASSWORD"
}

grafana_curl() {
  curl -fsS -u "${GRAFANA_USER}:${GRAFANA_PASSWORD}" \
    -H 'Content-Type: application/json' \
    "$@"
}

wait_for_grafana() {
  local i
  for i in $(seq 1 30); do
    if grafana_curl "${GRAFANA_URL}/api/health" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  die "Grafana not reachable at ${GRAFANA_URL}"
}

json_get() {
  local expr="$1"
  python3 -c "import json,sys; d=json.load(sys.stdin); print(${expr})"
}

ensure_team() {
  local name="$1"
  local id
  id="$(grafana_curl "${GRAFANA_URL}/api/teams/search?name=${name}" | json_get "d['teams'][0]['id'] if d.get('teams') else ''")" || true
  if [[ -n "${id}" && "${id}" != "None" ]]; then
    log "Team exists: ${name} (id=${id})"
    echo "${id}"
    return 0
  fi
  id="$(grafana_curl -X POST "${GRAFANA_URL}/api/teams" \
    -d "{\"name\":\"${name}\",\"email\":\"${name}@local\"}" | json_get "d['teamId']")"
  log "Created team: ${name} (id=${id})"
  echo "${id}"
}

folder_uid() {
  local title="$1"
  grafana_curl "${GRAFANA_URL}/api/folders" | python3 -c "
import json, sys
title = sys.argv[1]
for f in json.load(sys.stdin):
    if f.get('title') == title:
        print(f['uid'])
        break
" "${title}"
}

set_folder_team_view() {
  local folder_title="$1"
  shift
  local uid team_ids=("$@") items=() tid
  uid="$(folder_uid "${folder_title}")"
  [[ -n "${uid}" ]] || die "Folder not found: ${folder_title} (apply k8s/monitoring and wait for provisioning)"
  for tid in "${team_ids[@]}"; do
    items+=("{\"teamId\":${tid},\"permission\":${PERM_VIEW}}")
  done
  local body
  body="{\"items\":[$(IFS=,; echo "${items[*]}")]}"
  grafana_curl -X POST "${GRAFANA_URL}/api/folders/${uid}/permissions" -d "${body}" >/dev/null
  log "Folder ACL: ${folder_title} → team View (${team_ids[*]})"
}

ensure_viewer_user() {
  local login="$1" password="$2"
  local uid
  uid="$(grafana_curl "${GRAFANA_URL}/api/users/lookup?loginOrEmail=${login}" 2>/dev/null | json_get "d.get('id','')")" || uid=""
  if [[ -z "${uid}" || "${uid}" == "None" ]]; then
    grafana_curl -X POST "${GRAFANA_URL}/api/admin/users" \
      -d "{\"name\":\"${login}\",\"email\":\"${login}@local\",\"login\":\"${login}\",\"password\":\"${password}\",\"OrgId\":1}" >/dev/null
    uid="$(grafana_curl "${GRAFANA_URL}/api/users/lookup?loginOrEmail=${login}" | json_get "d['id']")"
    log "Created Grafana user: ${login} (Viewer)"
  else
    log "Grafana user exists: ${login}"
  fi
  # Org role Viewer (1). Editors bypass folder ACLs in OSS.
  grafana_curl -X PATCH "${GRAFANA_URL}/api/org/users/${uid}" \
    -d '{"role":"Viewer"}' >/dev/null 2>&1 || \
  grafana_curl -X PUT "${GRAFANA_URL}/api/org/users/${uid}" \
    -d "{\"role\":\"Viewer\"}" >/dev/null 2>&1 || true
  echo "${uid}"
}

add_user_to_team() {
  local team_id="$1" user_id="$2"
  grafana_curl -X POST "${GRAFANA_URL}/api/teams/${team_id}/members" \
    -d "{\"userId\":${user_id}}" >/dev/null 2>&1 || true
}

main() {
  load_admin_password
  wait_for_grafana

  local prod_team dev_team infra_team
  prod_team="$(ensure_team "${TEAM_PRODUCTION}")"
  dev_team="$(ensure_team "${TEAM_DEVELOPMENT}")"

  # Production: prod team only. Development: dev team only. Infrastructure: both (shared ops).
  set_folder_team_view "Production" "${prod_team}"
  set_folder_team_view "Development" "${dev_team}"
  set_folder_team_view "Infrastructure" "${prod_team}" "${dev_team}"

  if [[ -n "${DEV_GRAFANA_USER:-}" && -n "${DEV_GRAFANA_PASSWORD:-}" ]]; then
    local dev_uid
    dev_uid="$(ensure_viewer_user "${DEV_GRAFANA_USER}" "${DEV_GRAFANA_PASSWORD}")"
    add_user_to_team "${dev_team}" "${dev_uid}"
    log "Added ${DEV_GRAFANA_USER} to team ${TEAM_DEVELOPMENT} (Viewer — sees Development + Infrastructure folders only)"
  else
    log "Skip dev user (set DEV_GRAFANA_USER and DEV_GRAFANA_PASSWORD to create one)"
  fi

  log "Done. Org Admins retain full access. Assign humans to teams:"
  log "  ${TEAM_PRODUCTION} → Production folder (+ Infrastructure)"
  log "  ${TEAM_DEVELOPMENT} → Development folder (+ Infrastructure)"
  log "Grafana UI: Administration → Users and access → Teams"
}

main "$@"
