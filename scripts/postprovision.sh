#!/usr/bin/env bash

set -euo pipefail

if [[ -z "${APP_CONFIG_NAME:-}" ]]; then
  echo "APP_CONFIG_NAME is not set. Skipping App Configuration seeding."
  exit 0
fi

CONNECTION_STRING=""

if ! az account show --only-show-errors >/dev/null 2>&1; then
  echo "Azure CLI login not detected. Falling back to connection-string auth for App Configuration."

  if [[ -z "${AZURE_SUBSCRIPTION_ID:-}" || -z "${AZURE_RESOURCE_GROUP:-}" ]]; then
    echo "AZURE_SUBSCRIPTION_ID or AZURE_RESOURCE_GROUP is not set. Cannot retrieve App Configuration access keys."
    exit 1
  fi

  MGMT_TOKEN=$(azd auth token --scope https://management.azure.com/.default --output json | python3 -c 'import sys, json; print(json.load(sys.stdin)["token"])')

  CONNECTION_STRING=$(curl -sS -X POST \
    -H "Authorization: Bearer ${MGMT_TOKEN}" \
    -H "Content-Type: application/json" \
    --data '{}' \
    "https://management.azure.com/subscriptions/${AZURE_SUBSCRIPTION_ID}/resourceGroups/${AZURE_RESOURCE_GROUP}/providers/Microsoft.AppConfiguration/configurationStores/${APP_CONFIG_NAME}/listKeys?api-version=2024-05-01" \
    | python3 -c 'import sys, json; print(json.load(sys.stdin)["value"][0]["connectionString"])')
fi

echo "Seeding App Configuration store: ${APP_CONFIG_NAME}"

APP_CONFIG_ARGS=(--name "$APP_CONFIG_NAME")
if [[ -n "$CONNECTION_STRING" ]]; then
  APP_CONFIG_ARGS=(--connection-string "$CONNECTION_STRING")
fi

az appconfig kv set \
  "${APP_CONFIG_ARGS[@]}" \
  --key "WeatherDashboard:ApiUrl" \
  --value "https://api.open-meteo.com/v1/forecast" \
  --yes \
  --only-show-errors

az appconfig kv set \
  "${APP_CONFIG_ARGS[@]}" \
  --key "WeatherDashboard:RefreshIntervalSeconds" \
  --value "300" \
  --yes \
  --only-show-errors

az appconfig kv set \
  "${APP_CONFIG_ARGS[@]}" \
  --key "WeatherDashboard:Theme" \
  --value "light" \
  --yes \
  --only-show-errors

az appconfig feature set \
  "${APP_CONFIG_ARGS[@]}" \
  --feature "WeatherDashboard.ExtendedForecast" \
  --yes \
  --only-show-errors

az appconfig feature enable \
  "${APP_CONFIG_ARGS[@]}" \
  --feature "WeatherDashboard.ExtendedForecast" \
  --yes \
  --only-show-errors

echo "App Configuration seed complete."
