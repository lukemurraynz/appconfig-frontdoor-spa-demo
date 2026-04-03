import { loadConfig } from "./config";
import { fetchWeather, fetchForecast } from "./weather";
import type { AppConfig } from "./config";

async function init() {
  const statusEl = document.getElementById("status")!;
  const configSourceEl = document.getElementById("config-source")!;

  try {
    statusEl.textContent = "Loading configuration from Azure Front Door...";
    const config = await loadConfig();

    configSourceEl.textContent =
      `Config loaded at runtime via CDN | API: ${config.apiUrl} | ` +
      `Refresh: ${config.refreshIntervalSeconds}s | Theme: ${config.theme}`;

    document.documentElement.setAttribute("data-theme", config.theme);

    await refreshWeather(config);

    setInterval(
      () => refreshWeather(config),
      config.refreshIntervalSeconds * 1000
    );
  } catch (error) {
    statusEl.textContent = `Failed to load config: ${error}`;
    statusEl.classList.add("error");
  }
}

async function refreshWeather(config: AppConfig) {
  const weatherEl = document.getElementById("weather")!;
  const forecastEl = document.getElementById("forecast")!;
  const statusEl = document.getElementById("status")!;

  try {
    const weather = await fetchWeather(config);
    const useNewCardLayout = await config.featureManager.isEnabled(
      "WeatherDashboard.NewCardLayout"
    );

    weatherEl.innerHTML = `
      <div class="weather-card ${useNewCardLayout ? "layout-modern" : "layout-classic"}">
        <h2>${getWeatherEmoji(weather.weatherCode)} Auckland, NZ</h2>
        <p class="temp">${weather.temperature}°C</p>
        <p>Wind: ${weather.windSpeed} km/h</p>
        <p class="meta">Updated: ${weather.time}</p>
      </div>
    `;

    const showForecast = await config.featureManager.isEnabled(
      "WeatherDashboard.ExtendedForecast"
    );

    if (showForecast) {
      const forecast = await fetchForecast(config);
      forecastEl.innerHTML = `
        <h3>3-Day Forecast</h3>
        <div class="forecast-row">
          ${forecast
          .map(
            (day) => `
            <div class="forecast-card">
              <p class="meta">${day.date}</p>
              <p>${getWeatherEmoji(day.weatherCode)}</p>
              <p>${day.tempMax}° / ${day.tempMin}°</p>
            </div>`
          )
          .join("")}
        </div>
      `;
      forecastEl.style.display = "block";
    } else {
      forecastEl.style.display = "none";
    }

    statusEl.textContent =
      `Last refresh: ${new Date().toLocaleTimeString()} | ` +
      `Extended forecast: ${showForecast ? "ON" : "OFF"} | ` +
      `New card layout: ${useNewCardLayout ? "ON" : "OFF"} (feature flags)`;
  } catch (error) {
    statusEl.textContent = `Weather fetch failed: ${error}`;
  }
}

function getWeatherEmoji(code: number): string {
  if (code === 0) return "☀️";
  if (code <= 3) return "⛅";
  if (code <= 48) return "🌫️";
  if (code <= 67) return "🌧️";
  if (code <= 77) return "🌨️";
  if (code <= 82) return "🌧️";
  return "⛈️";
}

init();
