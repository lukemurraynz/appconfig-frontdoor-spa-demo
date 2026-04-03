import type { AppConfig } from "./config";

export interface WeatherData {
  temperature: number;
  windSpeed: number;
  weatherCode: number;
  time: string;
}

export interface ForecastDay {
  date: string;
  weatherCode: number;
  tempMax: number;
  tempMin: number;
}

export async function fetchWeather(config: AppConfig): Promise<WeatherData> {
  const params = new URLSearchParams({
    latitude: "-36.85",
    longitude: "174.76",
    current: "temperature_2m,wind_speed_10m,weather_code",
    timezone: "Pacific/Auckland",
  });

  const response = await fetch(`${config.apiUrl}?${params}`);

  if (!response.ok) {
    throw new Error(`Weather API returned ${response.status}`);
  }

  const data = await response.json();

  return {
    temperature: data.current.temperature_2m,
    windSpeed: data.current.wind_speed_10m,
    weatherCode: data.current.weather_code,
    time: data.current.time,
  };
}

export async function fetchForecast(
  config: AppConfig
): Promise<ForecastDay[]> {
  const params = new URLSearchParams({
    latitude: "-36.85",
    longitude: "174.76",
    daily: "weather_code,temperature_2m_max,temperature_2m_min",
    timezone: "Pacific/Auckland",
    forecast_days: "3",
  });

  const response = await fetch(`${config.apiUrl}?${params}`);

  if (!response.ok) {
    throw new Error(`Forecast API returned ${response.status}`);
  }

  const data = await response.json();

  return data.daily.time.map((date: string, i: number) => ({
    date,
    weatherCode: data.daily.weather_code[i],
    tempMax: data.daily.temperature_2m_max[i],
    tempMin: data.daily.temperature_2m_min[i],
  }));
}
