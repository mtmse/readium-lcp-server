#!/bin/bash
# Deploys the nginx + lcpserver + lsdserver images to an App Service as sidecar containers.
# Usage: deploy_sidecars.sh <app-name> <resource-group> <image-tag> [slot]
# If [slot] is given, deploys to that deployment slot instead of production.
# Idempotent: creates/updates the site containers, then ensures the app runs in sidecar mode.
set -euo pipefail

APP_NAME="$1"
RESOURCE_GROUP="$2"
IMAGE_TAG="$3"
SLOT="${4:-}"

TARGET=(--name "$APP_NAME" --resource-group "$RESOURCE_GROUP")
if [ -n "$SLOT" ]; then
  TARGET+=(--slot "$SLOT")
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SPEC_FILE="$(mktemp --suffix=.json)"
trap 'rm -f "$SPEC_FILE"' EXIT

sed "s|__IMAGE_TAG__|${IMAGE_TAG}|g" "$SCRIPT_DIR/sitecontainers.json" > "$SPEC_FILE"
echo "Deploying image tag '${IMAGE_TAG}' to ${APP_NAME} (${RESOURCE_GROUP}), slot: ${SLOT:-production}"
cat "$SPEC_FILE"

# Create or update all site containers from the spec
az webapp sitecontainers create "${TARGET[@]}" --sitecontainers-spec-file "$SPEC_FILE"

# Switch from Docker Compose to sidecar mode (no-op if already switched)
CURRENT_FX="$(az webapp config show "${TARGET[@]}" --query linuxFxVersion -o tsv)"
if [ "${CURRENT_FX,,}" != "sitecontainers" ]; then
  echo "Switching linuxFxVersion from '${CURRENT_FX%%|*}|...' to 'sitecontainers'"
  az webapp config set "${TARGET[@]}" --linux-fx-version "sitecontainers" --output none
fi

az webapp sitecontainers list "${TARGET[@]}" -o table
