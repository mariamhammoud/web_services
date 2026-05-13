#!/usr/bin/env bash
# Print the k3s node join token (sensitive). Run on the server only, as root.
set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "Run as root, e.g.: sudo $0" >&2
  exit 1
fi

TOKEN_FILE=/var/lib/rancher/k3s/server/node-token
if [[ ! -f "$TOKEN_FILE" ]]; then
  echo "Missing $TOKEN_FILE — is k3s server installed?" >&2
  exit 1
fi

echo "Join token on stdout (keep secret). Example: K3S_TOKEN=\$(sudo $0)" >&2
cat "$TOKEN_FILE"
