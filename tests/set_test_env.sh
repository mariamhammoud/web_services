#!/usr/bin/env bash
# Set environment variables for WordPress deployment tests

# Add local bin directories to PATH for pytest, kubeconform, and other tools
export PATH="$HOME/bin:$HOME/.local/bin:$PATH"

export WORDPRESS_DB_NAME=wordpress
export WORDPRESS_DB_USER=wpuser
export WORDPRESS_DB_PASSWORD=wpuser
export WORDPRESS_DB_HOST="192.168.100.11:3306"
export WORDPRESS_HOME="https://dev.wp.cloud-ip.cc"
export WORDPRESS_SITEURL="https://dev.wp.cloud-ip.cc"
export WORDPRESS_HTTP_URL="http://dev.wp.cloud-ip.cc/"
export WORDPRESS_HTTPS_URL="https://dev.wp.cloud-ip.cc/"
export WORDPRESS_SITE_TITLE="Dev WordPress"
export INTEGRATION_K8S_NAMESPACE="dev"
export INTEGRATION_HELM_RELEASE="wordpress"
export WORDPRESS_ADMIN_USER="admin"
# Set locally or let E2E tests read from cluster secret wordpress-helm-credentials:
# export WORDPRESS_ADMIN_PASSWORD="your-admin-password"

echo "WordPress test environment variables set:"
echo "WORDPRESS_DB_NAME=$WORDPRESS_DB_NAME"
echo "WORDPRESS_DB_USER=$WORDPRESS_DB_USER"
echo "WORDPRESS_DB_PASSWORD=$WORDPRESS_DB_PASSWORD"
echo "WORDPRESS_DB_HOST=$WORDPRESS_DB_HOST"
echo "WORDPRESS_HOME=$WORDPRESS_HOME"
echo "WORDPRESS_SITEURL=$WORDPRESS_SITEURL"
echo "WORDPRESS_HTTP_URL=$WORDPRESS_HTTP_URL"
echo "WORDPRESS_HTTPS_URL=$WORDPRESS_HTTPS_URL"
echo ""
echo "PATH updated to include: $HOME/bin and $HOME/.local/bin"
echo ""
echo "Run integration tests: pytest -m integration"
echo "Run E2E tests: pytest -m e2e"
echo "Run API tests only: pytest -m api"
echo "Run CI integration suite: bash scripts/ci-integration-test.sh"