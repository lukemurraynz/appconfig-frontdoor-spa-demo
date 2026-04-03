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

load_azd_env_into_shell() {
  while IFS='=' read -r key value; do
    value="$(printf '%s' "$value" | trim_quotes)"
    export "$key=$value"
  done < <(azd env get-values)
}

set_azd_outputs_from_json() {
  local outputs_json="$1"
  python3 - "$outputs_json" <<'PY'
import json
import sys

data = json.loads(sys.argv[1])
for key, entry in sorted(data.items()):
    value = entry.get("value", "")
    if isinstance(value, bool):
        value = str(value).lower()
    else:
        value = str(value)
    print(f"{key}={value}")
PY
}

manual_shared_provision() {
  local env_name="$1"
  local shared_profile_name="$2"
  local shared_profile_rg="$3"
  local shared_profile_subscription="$4"

  azd env select "$env_name" >/dev/null

  local env_subscription env_location env_rg
  env_subscription="$(azd env get-value AZURE_SUBSCRIPTION_ID 2>/dev/null | trim_quotes)"
  env_location="$(azd env get-value AZURE_LOCATION 2>/dev/null | trim_quotes)"
  env_rg="$(azd env get-value AZURE_RESOURCE_GROUP 2>/dev/null | trim_quotes)"

  if [[ -z "$env_subscription" ]]; then
    env_subscription="$CURRENT_SUBSCRIPTION"
    azd env set AZURE_SUBSCRIPTION_ID "$env_subscription" >/dev/null
  fi

  if [[ -z "$env_location" ]]; then
    env_location="$CURRENT_LOCATION"
    azd env set AZURE_LOCATION "$env_location" >/dev/null
  fi

  if [[ -z "$env_rg" ]]; then
    env_rg="rg-${env_name}"
    azd env set AZURE_RESOURCE_GROUP "$env_rg" >/dev/null
  fi

  azd env set SHARED_FRONTDOOR_PROFILE_NAME "$shared_profile_name" >/dev/null
  azd env set SHARED_FRONTDOOR_RESOURCE_GROUP_NAME "$shared_profile_rg" >/dev/null
  azd env set SHARED_FRONTDOOR_SUBSCRIPTION_ID "$shared_profile_subscription" >/dev/null

  echo "Provisioning shared-edge infrastructure for ${env_name} in ${env_rg}..."
  az group create \
    --subscription "$env_subscription" \
    --name "$env_rg" \
    --location "$env_location" \
    --only-show-errors >/dev/null

  local outputs_json
  outputs_json="$(az deployment group create \
    --subscription "$env_subscription" \
    --resource-group "$env_rg" \
    --name "shared-fd-${env_name}-$(date +%s)" \
    --template-file infra/main.bicep \
    --parameters environmentName="$env_name" \
    --parameters location="$env_location" \
    --parameters sharedFrontDoorProfileName="$shared_profile_name" \
    --parameters sharedFrontDoorResourceGroupName="$shared_profile_rg" \
    --parameters sharedFrontDoorSubscriptionId="$shared_profile_subscription" \
    --query properties.outputs \
    --output json)"

  while IFS='=' read -r key value; do
    azd env set "$key" "$value" >/dev/null
  done < <(set_azd_outputs_from_json "$outputs_json")

  load_azd_env_into_shell
  ./scripts/postprovision.sh

  echo "Deploying pre-built app artifact to ${env_name}..."
  azd deploy --no-prompt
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
  manual_shared_provision "$ENV_NAME" "$DEV_PROFILE_NAME" "$DEV_PROFILE_RG" "$DEV_PROFILE_SUB"

  FD=$(azd env get-value FRONTDOOR_ENDPOINT | trim_quotes)
  APP=$(azd env get-value APP_CONFIG_NAME | trim_quotes)
  echo "${ENV_NAME} Front Door endpoint: ${FD}"
  echo "${ENV_NAME} App Config: ${APP}.azconfig.io"
done

echo
echo "Done. Same built artifact deployed to separate environments behind one shared Front Door profile."
