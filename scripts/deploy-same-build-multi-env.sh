#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

DEV_ENV="${1:-dev}"
STAGING_ENV="${2:-staging}"
TARGET_ENVS=("$DEV_ENV" "$STAGING_ENV")

if [[ ${#TARGET_ENVS[@]} -lt 2 ]]; then
  echo "Usage: $0 [devEnvName] [stagingEnvName]"
  exit 1
fi

CURRENT_SUBSCRIPTION="${AZURE_SUBSCRIPTION_ID:-}"
if [[ -z "$CURRENT_SUBSCRIPTION" ]]; then
  CURRENT_SUBSCRIPTION=$(azd env get-values 2>/dev/null | awk -F= '/^AZURE_SUBSCRIPTION_ID=/{gsub(/"/,"",$2);print $2}')
fi

CURRENT_LOCATION="${AZURE_LOCATION:-newzealandnorth}"
if [[ -z "$CURRENT_LOCATION" ]]; then
  CURRENT_LOCATION="newzealandnorth"
fi

echo "Building single artifact once..."
npm run build

echo "Deploying same build artifact to environments: ${TARGET_ENVS[*]}"

for ENV_NAME in "${TARGET_ENVS[@]}"; do
  echo
  echo "--- Environment: ${ENV_NAME} ---"

  if ! azd env select "$ENV_NAME" >/dev/null 2>&1; then
    echo "Environment '${ENV_NAME}' not found. Creating it..."
    azd env new "$ENV_NAME" --subscription "$CURRENT_SUBSCRIPTION" --location "$CURRENT_LOCATION" --no-prompt
  fi

  echo "Provisioning infrastructure for ${ENV_NAME}..."
  azd provision --no-prompt

  echo "Deploying pre-built app artifact to ${ENV_NAME}..."
  azd deploy --no-prompt

  FD=$(azd env get-values | awk -F= '/^FRONTDOOR_ENDPOINT=/{gsub(/"/,"",$2);print $2}')
  APP=$(azd env get-values | awk -F= '/^APP_CONFIG_NAME=/{gsub(/"/,"",$2);print $2}')
  echo "${ENV_NAME} Front Door: ${FD}"
  echo "${ENV_NAME} App Config: ${APP}.azconfig.io"
done

echo
 echo "Done. Same built artifact deployed to both environments."
