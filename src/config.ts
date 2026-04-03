import { loadFromAzureFrontDoor } from "@azure/app-configuration-provider";
import {
  FeatureManager,
  ConfigurationMapFeatureFlagProvider,
} from "@microsoft/feature-management";

export interface AppConfig {
  apiUrl: string;
  refreshIntervalSeconds: number;
  theme: "light" | "dark";
  featureManager: FeatureManager;
}

const isBrowser = typeof window !== "undefined";
const isLocalDev =
  isBrowser &&
  (window.location.hostname === "localhost" ||
    window.location.hostname === "127.0.0.1");
const isDirectStaticWebAppHost =
  isBrowser && window.location.hostname.endsWith(".azurestaticapps.net");

const AFD_ENDPOINT = isLocalDev
  ? import.meta.env.VITE_AFD_ENDPOINT ?? window.location.origin
  : isBrowser
    ? window.location.origin
    : import.meta.env.VITE_AFD_ENDPOINT ??
    "https://weather-config-xxxxxxxxx.z01.azurefd.net";

export async function loadConfig(): Promise<AppConfig> {
  if (isDirectStaticWebAppHost && !import.meta.env.VITE_AFD_ENDPOINT) {
    throw new Error(
      "This demo must be opened through the Azure Front Door URL, not the direct Static Web App hostname."
    );
  }

  const settingsMap = await loadFromAzureFrontDoor(AFD_ENDPOINT, {
    selectors: [{ keyFilter: "WeatherDashboard:*" }],
    featureFlagOptions: { enabled: true },
    refreshOptions: {
      enabled: true,
      refreshIntervalInMs: 60_000,
    },
  });

  const featureManager = new FeatureManager(
    new ConfigurationMapFeatureFlagProvider(settingsMap)
  );

  return {
    apiUrl:
      settingsMap.get("WeatherDashboard:ApiUrl") ??
      "https://api.open-meteo.com/v1/forecast",
    refreshIntervalSeconds: parseInt(
      settingsMap.get("WeatherDashboard:RefreshIntervalSeconds") ?? "300",
      10
    ),
    theme:
      (settingsMap.get("WeatherDashboard:Theme") as "light" | "dark") ??
      "light",
    featureManager,
  };
}
