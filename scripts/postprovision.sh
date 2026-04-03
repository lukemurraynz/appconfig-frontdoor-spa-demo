#!/usr/bin/env bash

set -euo pipefail

if [[ -z "${APP_CONFIG_NAME:-}" ]]; then
  echo "APP_CONFIG_NAME is not set. Skipping App Configuration seeding."
  exit 0
fi

echo "Seeding App Configuration store: ${APP_CONFIG_NAME}"

az appconfig kv set \
  --name "$APP_CONFIG_NAME" \
  --key "WeatherDashboard:ApiUrl" \
  --value "https://api.open-meteo.com/v1/forecast" \
  --yes \
  --only-show-errors

az appconfig kv set \
  --name "$APP_CONFIG_NAME" \
  --key "WeatherDashboard:RefreshIntervalSeconds" \
  --value "300" \
  --yes \
  --only-show-errors

az appconfig kv set \
  --name "$APP_CONFIG_NAME" \
  --key "WeatherDashboard:Theme" \
  --value "light" \
  --yes \
  --only-show-errors

az appconfig feature set \
  --name "$APP_CONFIG_NAME" \
  --feature "WeatherDashboard.ExtendedForecast" \
  --yes \
  --only-show-errors

az appconfig feature enable \
  --name "$APP_CONFIG_NAME" \
  --feature "WeatherDashboard.ExtendedForecast" \
  --yes \
  --only-show-errors

echo "App Configuration seed complete."
