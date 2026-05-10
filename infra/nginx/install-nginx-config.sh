#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-http}"

if [ "$MODE" = "http" ]; then
  CONFIG_FILE="infra/nginx/wordpress-http.conf"
elif [ "$MODE" = "https" ]; then
  CONFIG_FILE="infra/nginx/wordpress-https.conf"
else
  echo "Usage: $0 [http|https]"
  exit 1
fi

sudo cp "$CONFIG_FILE" /etc/nginx/sites-available/wordpress
sudo ln -sf /etc/nginx/sites-available/wordpress /etc/nginx/sites-enabled/wordpress
sudo rm -f /etc/nginx/sites-enabled/default

sudo nginx -t
sudo systemctl restart nginx

echo "Installed $MODE Nginx config successfully."
