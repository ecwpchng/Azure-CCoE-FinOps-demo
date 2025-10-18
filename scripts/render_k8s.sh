#!/usr/bin/env bash
set -euo pipefail

TF_DIR="terraform"
OUT="k8s/app/deployment.yaml"
TEMPLATE="k8s/app/deployment.tmpl.yaml"

ACR_LOGIN_SERVER=$(cd "$TF_DIR" && terraform output -raw acr_login_server)
PG_FQDN=$(cd "$TF_DIR" && terraform output -raw pg_fqdn)
PG_ADMIN_USER=$(cd "$TF_DIR" && terraform output -raw pg_admin_user)

# Try both env names for convenience
PG_ADMIN_PASSWORD="${DB_ADMIN_PASSWORD:-${TF_VAR_db_admin_password:-}}"

if [ -z "$PG_ADMIN_PASSWORD" ]; then
  echo "ERROR: Please export DB_ADMIN_PASSWORD or TF_VAR_db_admin_password before running 'make render'."
  exit 1
fi

sed \
  -e "s#__ACR_LOGIN_SERVER__#${ACR_LOGIN_SERVER}#g" \
  -e "s#__PG_FQDN__#${PG_FQDN}#g" \
  -e "s#__PG_ADMIN_USER__#${PG_ADMIN_USER}#g" \
  -e "s#__PG_ADMIN_PASSWORD__#${PG_ADMIN_PASSWORD}#g" \
  "$TEMPLATE" > "$OUT"

echo "Rendered $OUT with Terraform outputs."
