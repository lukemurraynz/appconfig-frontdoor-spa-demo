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

ensure_env() {
  local env_name="$1"
  if ! azd env select "$env_name" >/dev/null 2>&1; then
    echo "Environment '${env_name}' not found. Creating it..."
    azd env new "$env_name" --subscription "$CURRENT_SUBSCRIPTION" --location "$CURRENT_LOCATION" --no-prompt
  fi
}

trim_quotes() {
  sed 's/^"//' | sed 's/"$//'
}

CURRENT_SUBSCRIPTION="${AZURE_SUBSCRIPTION_ID:-}"
if [[ -z "$CURRENT_SUBSCRIPTION" ]]; then
  CURRENT_SUBSCRIPTION=$(az account show --query id --output tsv)
fi

CURRENT_LOCATION="${AZURE_LOCATION:-newzealandnorth}"
if [[ -z "$CURRENT_LOCATION" ]]; then
  CURRENT_LOCATION="newzealandnorth"
fi

echo "Building single artifact once..."
npm run build

echo "Deploying same build artifact to environments behind one shared Front Door profile: ${TARGET_ENVS[*]}"

echo
echo "--- Shared edge owner environment: ${DEV_ENV} ---"
ensure_env "$DEV_ENV"
echo "Provisioning infrastructure for ${DEV_ENV}..."
azd provision --no-prompt

echo "Deploying pre-built app artifact to ${DEV_ENV}..."
azd deploy --no-prompt

DEV_FD=$(azd env get-value FRONTDOOR_ENDPOINT | trim_quotes)
DEV_APP=$(azd env get-value APP_CONFIG_NAME | trim_quotes)
DEV_PROFILE_NAME=$(azd env get-value FRONTDOOR_PROFILE_NAME | trim_quotes)
DEV_PROFILE_RG=$(azd env get-value FRONTDOOR_PROFILE_RESOURCE_GROUP | trim_quotes)
DEV_PROFILE_SUB=$(azd env get-value FRONTDOOR_PROFILE_SUBSCRIPTION_ID | trim_quotes)

echo "${DEV_ENV} Front Door endpoint: ${DEV_FD}"
echo "${DEV_ENV} App Config: ${DEV_APP}.azconfig.io"

for ENV_NAME in "${TARGET_ENVS[@]:1}"; do
  echo
  echo "--- Shared Front Door consumer environment: ${ENV_NAME} ---"
  ensure_env "$ENV_NAME"

  # Wire this environment to the shared Front Door profile via azd env vars.
  # azd provision reads these through main.parameters.json and passes them to Bicep.
  azd env set SHARED_FRONTDOOR_PROFILE_NAME "$DEV_PROFILE_NAME"
  azd env set SHARED_FRONTDOOR_RESOURCE_GROUP_NAME "$DEV_PROFILE_RG"
  azd env set SHARED_FRONTDOOR_SUBSCRIPTION_ID "$DEV_PROFILE_SUB"

  echo "Provisioning infrastructure for ${ENV_NAME} (shared Front Door: ${DEV_PROFILE_NAME})..."
  azd provision --no-prompt

  echo "Deploying pre-built app artifact to ${ENV_NAME}..."
  azd deploy --no-prompt

  FD=$(azd env get-value FRONTDOOR_ENDPOINT | trim_quotes)
  APP=$(azd env get-value APP_CONFIG_NAME | trim_quotes)
  echo "${ENV_NAME} Front Door endpoint: ${FD}"
  echo "${ENV_NAME} App Config: ${APP}.azconfig.io"
done

echo
echo "Done. Same built artifact deployed to separate environments behind one shared Front Door profile."
