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

This repository now includes `azd` infrastructure so you can provision the demo resources in one go:

1. From the repository root (`appconfig-frontdoor-spa-demo`), run:

   ```bash
   azd up
   ```

2. `azd` provisions for a single environment:
   - Azure App Configuration
   - Azure Front Door Standard profile, endpoint, origin group, origin, and route
   - Managed identity + `App Configuration Data Reader` role assignment for Front Door

3. A post-provision hook seeds demo key-values and feature flags automatically:
   - `WeatherDashboard:ApiUrl`
   - `WeatherDashboard:RefreshIntervalSeconds`
   - `WeatherDashboard:Theme`
   - `WeatherDashboard.ExtendedForecast` (enabled)
   - `WeatherDashboard.NewCardLayout` (environment-dependent)

   Environment profiles are applied automatically during post-provision:
   - `dev`: `Theme=light`, `RefreshIntervalSeconds=300`, `ExtendedForecast=ON`, `NewCardLayout=OFF`
   - `staging`: `Theme=dark`, `RefreshIntervalSeconds=120`, `ExtendedForecast=OFF`, `NewCardLayout=ON`

4. After `azd up`, open the deployed Front Door endpoint and use the app immediately.
   - The deployed SPA now defaults to its own origin (Front Door) for runtime config fetch.
   - You only need to set `VITE_AFD_ENDPOINT` when running `npm run dev` locally.

> Notes:
>
> - Front Door + App Configuration integration is currently preview and may require relevant resource providers to be registered in your subscription.
> - If you need a different region, set `AZURE_LOCATION` before `azd up`.
> - `Microsoft.Web/staticSites` is only available in a subset of regions. If `AZURE_LOCATION` is unsupported (for example `newzealandnorth`), this template automatically falls back Static Web Apps to `eastasia` while keeping other regional resources in your selected region.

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

## Demo workflows

### Same build, multiple environments on one shared Front Door profile

Build once and deploy the exact same SPA artifact to two environments while keeping:

- separate Static Web Apps
- separate App Configuration stores
- one shared Azure Front Door profile with a dedicated endpoint per environment

```bash
bash scripts/deploy-same-build-multi-env.sh dev staging
```

How it works:

- the first environment (`dev` by default) provisions the shared Front Door profile
- the second environment (`staging` by default) provisions its own Static Web App and App Configuration store, but attaches them to the same Front Door profile through a separate endpoint
- the SPA still reads runtime configuration from its own environment's App Configuration store through its own Front Door endpoint

This keeps the demo production-shaped: one shared edge, multiple isolated environment backends, one application build.

### Live toggle demo (no redeploy)

Apply runtime config/flag changes and verify values are read through Front Door:

```bash
bash scripts/demo-live-toggle.sh
```
