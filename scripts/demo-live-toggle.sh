#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP=$(azd env get-values | awk -F= '/^APP_CONFIG_NAME=/{gsub(/"/,"",$2);print $2}')
FD=$(azd env get-values | awk -F= '/^FRONTDOOR_ENDPOINT=/{gsub(/"/,"",$2);print $2}')
SUB=$(azd env get-values | awk -F= '/^AZURE_SUBSCRIPTION_ID=/{gsub(/"/,"",$2);print $2}')
RG=$(azd env get-values | awk -F= '/^AZURE_RESOURCE_GROUP=/{gsub(/"/,"",$2);print $2}')

if [[ -z "$APP" || -z "$FD" || -z "$SUB" || -z "$RG" ]]; then
  echo "Missing azd environment values. Run: azd up"
  exit 1
fi

MGMT_TOKEN=$(azd auth token --scope https://management.azure.com/.default --output json | python3 -c 'import sys, json; print(json.load(sys.stdin)["token"])')

CONN=$(curl -sS -X POST \
  -H "Authorization: Bearer ${MGMT_TOKEN}" \
  -H "Content-Type: application/json" \
  --data '{}' \
  "https://management.azure.com/subscriptions/${SUB}/resourceGroups/${RG}/providers/Microsoft.AppConfiguration/configurationStores/${APP}/listKeys?api-version=2025-06-01-preview" \
  | python3 -c 'import sys, json; print(json.load(sys.stdin)["value"][0]["connectionString"])')

echo "Before toggles (via Front Door provider):"
node --input-type=module -e "
import { loadFromAzureFrontDoor } from '@azure/app-configuration-provider';
import { FeatureManager, ConfigurationMapFeatureFlagProvider } from '@microsoft/feature-management';
const fd = process.argv[1];
const map = await loadFromAzureFrontDoor(fd, {
  selectors: [{ keyFilter: 'WeatherDashboard:*' }],
  featureFlagOptions: { enabled: true },
  refreshOptions: { enabled: true, refreshIntervalInMs: 60_000 }
});
const fm = new FeatureManager(new ConfigurationMapFeatureFlagProvider(map));
console.log(' theme=', map.get('WeatherDashboard:Theme'));
console.log(' refresh=', map.get('WeatherDashboard:RefreshIntervalSeconds'));
console.log(' extendedForecast=', await fm.isEnabled('WeatherDashboard.ExtendedForecast'));
console.log(' newCardLayout=', await fm.isEnabled('WeatherDashboard.NewCardLayout'));
" "$FD"

echo
echo "Applying live toggles..."
az appconfig kv set --connection-string "$CONN" --key "WeatherDashboard:Theme" --value "dark" --yes --only-show-errors >/dev/null
az appconfig kv set --connection-string "$CONN" --key "WeatherDashboard:RefreshIntervalSeconds" --value "90" --yes --only-show-errors >/dev/null

az appconfig feature set --connection-string "$CONN" --feature "WeatherDashboard.ExtendedForecast" --yes --only-show-errors >/dev/null
az appconfig feature set --connection-string "$CONN" --feature "WeatherDashboard.NewCardLayout" --yes --only-show-errors >/dev/null

az appconfig feature enable --connection-string "$CONN" --feature "WeatherDashboard.ExtendedForecast" --yes --only-show-errors >/dev/null
az appconfig feature enable --connection-string "$CONN" --feature "WeatherDashboard.NewCardLayout" --yes --only-show-errors >/dev/null

echo "Waiting 15 seconds for edge cache to refresh..."
for i in {1..15}; do
  printf '.'
  sleep 1
done
echo

echo "After toggles (via Front Door provider):"
node --input-type=module -e "
import { loadFromAzureFrontDoor } from '@azure/app-configuration-provider';
import { FeatureManager, ConfigurationMapFeatureFlagProvider } from '@microsoft/feature-management';
const fd = process.argv[1];
const map = await loadFromAzureFrontDoor(fd, {
  selectors: [{ keyFilter: 'WeatherDashboard:*' }],
  featureFlagOptions: { enabled: true },
  refreshOptions: { enabled: true, refreshIntervalInMs: 60_000 }
});
const fm = new FeatureManager(new ConfigurationMapFeatureFlagProvider(map));
console.log(' theme=', map.get('WeatherDashboard:Theme'));
console.log(' refresh=', map.get('WeatherDashboard:RefreshIntervalSeconds'));
console.log(' extendedForecast=', await fm.isEnabled('WeatherDashboard.ExtendedForecast'));
console.log(' newCardLayout=', await fm.isEnabled('WeatherDashboard.NewCardLayout'));
" "$FD"

echo
echo "Live toggle demo complete. Open: ${FD}"
