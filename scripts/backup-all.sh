#!/usr/bin/env bash
# Run all logical backups (MariaDB + WordPress PVCs). Requires admin kubeconfig.
#
#   bash scripts/backup-all.sh
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "==> MariaDB (dev schema)"
bash scripts/backup-mariadb.sh dev wordpress

echo ""
echo "==> MariaDB (prod schema on dev MariaDB pod)"
bash scripts/backup-mariadb.sh dev wordpress_prod

echo ""
echo "==> WordPress PVC (dev)"
bash scripts/backup-wordpress-pvc.sh dev

echo ""
echo "==> WordPress PVC (prod)"
bash scripts/backup-wordpress-pvc.sh prod

echo ""
echo "All backups complete under $ROOT/backups/"
