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

log() { printf '%s\n' "$*" >&2; }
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
  [[ -n "${GRAFANA_PASSWORD}" ]] || die "$(cat <<EOF
Could not load Grafana admin password.
  • On k8s-master: export KUBECONFIG=/etc/rancher/k3s/k3s.yaml  (reads secret monitoring/grafana-admin)
  • Any host: export GRAFANA_PASSWORD='<admin-password>' GRAFANA_URL=http://192.168.100.30:3000
DEV_GRAFANA_USER / DEV_GRAFANA_PASSWORD only set the new dev account; they are not the admin login.
EOF
)"
}

grafana_curl() {
  local out http_code allow_fail="${GRAFANA_CURL_ALLOW_FAIL:-0}"
  out="$(mktemp)"
  http_code="$(
    curl -sS -u "${GRAFANA_USER}:${GRAFANA_PASSWORD}" \
      -H 'Content-Type: application/json' \
      -o "${out}" -w '%{http_code}' \
      "$@"
  )"
  if [[ "${http_code}" -lt 200 || "${http_code}" -ge 300 ]]; then
    if [[ "${allow_fail}" == "1" ]]; then
      rm -f "${out}"
      return 1
    fi
    die "Grafana API HTTP ${http_code}: $(tr -d '\n' <"${out}" | head -c 500)"
  fi
  cat "${out}"
  rm -f "${out}"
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
  id="$(
    grafana_curl "${GRAFANA_URL}/api/teams/search?query=${name}" \
      | json_get "next((t['id'] for t in d.get('teams', []) if t.get('name') == '${name}'), '')"
  )" || id=""
  if [[ -n "${id}" && "${id}" != "None" ]]; then
    log "Team exists: ${name} (id=${id})"
    printf '%s' "${id}"
    return 0
  fi
  id="$(grafana_curl -X POST "${GRAFANA_URL}/api/teams" \
    -d "{\"name\":\"${name}\",\"email\":\"${name}@wp.cloud-ip.cc\"}" \
    | json_get "d.get('teamId') or d.get('id','')")"
  [[ -n "${id}" && "${id}" != "None" ]] || die "Could not create team ${name}"
  log "Created team: ${name} (id=${id})"
  printf '%s' "${id}"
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
  local uid team_ids=("$@") tid
  uid="$(folder_uid "${folder_title}")"
  [[ -n "${uid}" ]] || die "Folder not found: ${folder_title} (apply k8s/monitoring and wait for provisioning)"
  for tid in "${team_ids[@]}"; do
    [[ "${tid}" =~ ^[0-9]+$ ]] || die "Invalid team id '${tid}' for folder ${folder_title}"
    # Grafana 11: resource permissions API (replaces legacy folder permissions in many setups)
    if GRAFANA_CURL_ALLOW_FAIL=1 grafana_curl -X POST \
      "${GRAFANA_URL}/api/access-control/folders/${uid}/teams/${tid}" \
      -d '{"permission":"View"}' >/dev/null; then
      :
    else
      grafana_curl -X POST "${GRAFANA_URL}/api/folders/${uid}/permissions" \
        -d "{\"items\":[{\"teamId\":${tid},\"permission\":1}]}" >/dev/null
    fi
  done
  log "Folder ACL: ${folder_title} → team View (${team_ids[*]})"
}

ensure_viewer_user() {
  local login="$1" password="$2"
  local uid
  uid="$(GRAFANA_CURL_ALLOW_FAIL=1 grafana_curl "${GRAFANA_URL}/api/users/lookup?loginOrEmail=${login}" | json_get "d.get('id','')")" || uid=""
  if [[ -z "${uid}" || "${uid}" == "None" ]]; then
    grafana_curl -X POST "${GRAFANA_URL}/api/admin/users" \
      -d "{\"name\":\"${login}\",\"email\":\"${login}@local\",\"login\":\"${login}\",\"password\":\"${password}\",\"OrgId\":1}" >/dev/null
    uid="$(grafana_curl "${GRAFANA_URL}/api/users/lookup?loginOrEmail=${login}" | json_get "d['id']")"
    log "Created Grafana user: ${login} (Viewer)"
  else
    log "Grafana user exists: ${login}"
  fi
  # Org role Viewer (1). Editors bypass folder ACLs in OSS.
  GRAFANA_CURL_ALLOW_FAIL=1 grafana_curl -X PATCH "${GRAFANA_URL}/api/org/users/${uid}" \
    -d '{"role":"Viewer"}' >/dev/null || \
  GRAFANA_CURL_ALLOW_FAIL=1 grafana_curl -X PUT "${GRAFANA_URL}/api/org/users/${uid}" \
    -d '{"role":"Viewer"}' >/dev/null || true
  echo "${uid}"
}

add_user_to_team() {
  local team_id="$1" user_id="$2"
  GRAFANA_CURL_ALLOW_FAIL=1 grafana_curl -X POST "${GRAFANA_URL}/api/teams/${team_id}/members" \
    -d "{\"userId\":${user_id}}" >/dev/null || true
}

main() {
  load_admin_password
  wait_for_grafana

  local prod_team dev_team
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
