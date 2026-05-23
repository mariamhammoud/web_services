#!/usr/bin/env bash
# Shared Terraform install helpers (sourced by bootstrap / terraform-upgrade).
# Installs to /usr/local/bin so it wins over apt's /usr/bin/terraform when PATH is normal.

terraform_install_resolve_version() {
  local want="${1:-latest}"
  if [[ -z "${want}" || "${want}" == "latest" ]]; then
    python3 - <<'PY'
import json
import urllib.request

data = json.load(
    urllib.request.urlopen(
        "https://api.releases.hashicorp.com/v1/releases/terraform/latest",
        timeout=60,
    )
)
print(data["version"])
PY
  else
    echo "${want}"
  fi
}

terraform_install_binary() {
  local ver="$1"
  local deb_arch zip_arch tmp zip
  deb_arch="$(dpkg --print-architecture)"
  case "${deb_arch}" in
    amd64) zip_arch=amd64 ;;
    arm64) zip_arch=arm64 ;;
    *)
      echo "Unsupported architecture for Terraform zip: ${deb_arch}" >&2
      return 1
      ;;
  esac
  zip="terraform_${ver}_linux_${zip_arch}.zip"
  tmp="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmp}'" RETURN
  echo "    download https://releases.hashicorp.com/terraform/${ver}/${zip}"
  curl -fsSL "https://releases.hashicorp.com/terraform/${ver}/${zip}" -o "${tmp}/${zip}"
  unzip -qo "${tmp}/${zip}" -d "${tmp}"
  install -d /usr/local/bin
  install -m 0755 "${tmp}/terraform" /usr/local/bin/terraform
}

terraform_install_remove_apt_package() {
  if dpkg -s terraform &>/dev/null; then
    echo "==> Remove apt terraform package (avoids /usr/bin/terraform shadowing)"
    apt-get remove -y -qq terraform || apt-get purge -y -qq terraform
  fi
}

terraform_install_verify() {
  if [[ ! -x /usr/local/bin/terraform ]]; then
    echo "Install failed: /usr/local/bin/terraform missing" >&2
    return 1
  fi
  echo "==> which terraform: $(command -v terraform || true)"
  /usr/local/bin/terraform version
}
