# Weather Dashboard - Azure App Configuration + Front Door Demo

A minimal Vite/TypeScript SPA that loads configuration and feature flags at runtime from Azure App Configuration via Azure Front Door, instead of using build-time environment variables.

Companion code for the blog post: [Kill Your Build-Time Environment Variables](https://luke.geek.nz/azure/appconfig-frontdoor-spa/)

## Prerequisites

- Node.js 22+
- Azure subscription
- Azure App Configuration store (Free or Standard)
- Azure Front Door profile connected to the App Configuration store

## Quick Start

```bash
npm install
npm run dev
```

## Dev Container (recommended)

This repo includes a `.devcontainer` setup with Node.js 22, Azure CLI, Azure Developer CLI (`azd`), and Bicep support.

1. Open the repository in VS Code.
2. Run **Dev Containers: Reopen in Container**.
3. After the container finishes setup, run:

   ```bash
   azd auth login
   azd up
   npm run dev
   ```

The container bootstrap script also installs project dependencies automatically.

> Note: Azure Front Door client-side loading currently uses the preview JavaScript provider API exposed by `@azure/app-configuration-provider`.

## Azure Setup

1. Create an App Configuration store and add these key-values:

   | Key                                       | Value                                    |
   | ----------------------------------------- | ---------------------------------------- |
   | `WeatherDashboard:ApiUrl`                 | `https://api.open-meteo.com/v1/forecast` |
   | `WeatherDashboard:RefreshIntervalSeconds` | `300`                                    |
   | `WeatherDashboard:Theme`                  | `light`                                  |

2. Add a feature flag:

   ```bash
   az appconfig feature set --name <your-store> \
     --feature "WeatherDashboard.ExtendedForecast" -y
   az appconfig feature enable --name <your-store> \
     --feature "WeatherDashboard.ExtendedForecast" -y
   ```

3. Connect Azure Front Door to the App Configuration store:
   - Key filter: `WeatherDashboard:*`
   - Feature flag filter: `WeatherDashboard.*`

4. Set the Front Door endpoint URL:

   ```bash
   # Option A: environment variable
   VITE_AFD_ENDPOINT=https://your-endpoint.z01.azurefd.net npm run dev

   # Option B: put it in .env for local development
   echo 'VITE_AFD_ENDPOINT=https://your-endpoint.z01.azurefd.net' > .env

   # Option C: edit src/config.ts directly for testing
   ```

## Deploy Azure resources with azd

### Single environment

To provision a standalone environment with its own Front Door, App Configuration, and Static Web App:

```bash
azd up
```

`azd` provisions:
- Azure App Configuration
- Azure Front Door Standard profile, endpoint, origin group, origin, and route
- Managed identity + `App Configuration Data Reader` role assignment for Front Door

A post-provision hook seeds demo key-values and feature flags automatically:
- `WeatherDashboard:ApiUrl`
- `WeatherDashboard:RefreshIntervalSeconds`
- `WeatherDashboard:Theme`
- `WeatherDashboard.ExtendedForecast` (enabled)
- `WeatherDashboard.NewCardLayout` (environment-dependent)

Environment profiles are applied automatically during post-provision:
- `dev`: `Theme=light`, `RefreshIntervalSeconds=300`, `ExtendedForecast=ON`, `NewCardLayout=OFF`
- `staging`: `Theme=dark`, `RefreshIntervalSeconds=120`, `ExtendedForecast=OFF`, `NewCardLayout=ON`

After `azd up`, open the deployed Front Door endpoint and use the app immediately. You only need to set `VITE_AFD_ENDPOINT` when running `npm run dev` locally.

### Multiple environments sharing one Front Door

To deploy `dev` and `staging` as separate environments that share a single Front Door profile — each with their own App Configuration store and Static Web App — run:

```bash
bash scripts/deploy-same-build-multi-env.sh dev staging
```

This script:
1. Builds the SPA **once**
2. Provisions `dev` with its own Front Door profile (`azd provision`)
3. Reads the Front Door profile name and resource group from `dev`'s azd outputs
4. Sets `SHARED_FRONTDOOR_PROFILE_NAME`, `SHARED_FRONTDOOR_RESOURCE_GROUP_NAME`, and `SHARED_FRONTDOOR_SUBSCRIPTION_ID` on the `staging` azd environment
5. Provisions `staging` with `azd provision` — Bicep reuses the existing Front Door profile and adds a new endpoint and origin groups for staging's backends
6. Deploys the same pre-built artifact to both environments

Each environment gets its own Front Door **endpoint** (and therefore its own URL), its own App Configuration store seeded with environment-specific values, and its own Static Web App. No environment can read or affect the other's configuration.

To inspect or re-run provisioning for a single environment manually:

```bash
# Make staging reuse an existing Front Door profile
azd env select staging
azd env set SHARED_FRONTDOOR_PROFILE_NAME  <profile-name>
azd env set SHARED_FRONTDOOR_RESOURCE_GROUP_NAME  <resource-group>
azd env set SHARED_FRONTDOOR_SUBSCRIPTION_ID  <subscription-id>
azd provision
```

Leave the `SHARED_FRONTDOOR_*` vars unset (or empty) and `azd provision` creates a new dedicated Front Door profile for that environment instead.

> Notes:
>
> - Front Door + App Configuration integration is currently preview and may require relevant resource providers (`Microsoft.Cdn`, `Microsoft.AppConfiguration`) to be registered in your subscription.
> - If you need a different region, set `AZURE_LOCATION` before `azd up`.
> - `Microsoft.Web/staticSites` is only available in a subset of regions. If `AZURE_LOCATION` is unsupported (for example `newzealandnorth`), this template automatically falls back Static Web Apps to `eastasia` while keeping other regional resources in your selected region.
> - The Front Door config route exposes `/kv/*` broadly. The client SDK scopes the actual keys fetched via the `keyFilter: "WeatherDashboard:*"` selector at query time. In production, consider narrowing the route pattern to a specific key prefix to prevent other keys from being accessible through the Front Door endpoint. See [Microsoft docs on filter configuration](https://learn.microsoft.com/azure/azure-app-configuration/how-to-connect-azure-front-door?WT.mc_id=AZ-MVP-5004796#endpoint-configuration-settings) for details.

## Docker

```bash
docker build -t weather-dashboard .
docker run -p 8080:80 weather-dashboard
```

No build args needed. The same image works in every environment.

## What This Demonstrates

- **Runtime config fetch**: Configuration arrives as an HTTP response, not compiled constants
- **Single build artifact**: The Docker image is identical across dev/staging/prod
- **Live config updates**: Change values in the Azure portal; the app picks them up on the next refresh interval
- **No auth required from the browser**: Front Door handles authentication to App Configuration via managed identity
- **Feature flags**: Toggle the extended forecast section on/off from the Azure portal without redeploying
- **Progressive rollout**: `WeatherDashboard.NewCardLayout` lets you roll out and roll back visual changes instantly
- **Works on Static Web Apps**: Pure client-side fetch; no server runtime needed

## Why this demo uses Front Door (instead of direct App Configuration access)

This project intentionally fetches App Configuration through Azure Front Door from the browser.

- A static SPA has no trusted backend to hold secrets or broker tokens.
- Direct browser access to App Configuration would require exposing credentials or adding a separate backend service.
- Front Door can authenticate to App Configuration with managed identity and keeps that trust boundary server-side.
- This preserves the demo goal: one immutable build artifact, environment-specific runtime config, and feature-flag control without redeploys.

In short: Front Door is what makes this runtime-config pattern work securely for a pure static frontend.

## Demo workflows

### Same build, multiple environments on one shared Front Door profile

```bash
bash scripts/deploy-same-build-multi-env.sh dev staging
```

See [Multiple environments sharing one Front Door](#multiple-environments-sharing-one-front-door) above for a full explanation of how this works.

### Live toggle demo (no redeploy)

Apply runtime config/flag changes and verify values are read through Front Door:

```bash
bash scripts/demo-live-toggle.sh
```
