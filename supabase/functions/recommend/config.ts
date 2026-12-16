// Настраиваемые веса. Любое поле можно переопределить строкой в таблице reco_config (ключи "weights" и "params").

/** Насколько важно действие пользователя (для профиля вкуса). */
export const DEFAULT_WEIGHTS = {
  favoriteTitle: 5,
  favoriteActor: 4,
  favoriteDirector: 3,
  saved: 2,
  /** Лежит в «Watched»: посмотрел — интерес сильнее, чем «на потом». */
  watched: 3,
  notInterested: -2,
  /** Оценка 1–10 звёзд: плохие — от -5 до -2, хорошие — слабый плюс. */
  rating: { "1": -5, "2": -4, "3": -3, "4": -2, "5": 0, "6": 0, "7": 1, "8": 2, "9": 3, "10": 3 } as Record<string, number>,
};

/** Параметры ранжирования и сборки. */
export const DEFAULT_PARAMS = {
  // Слагаемые оценки кандидата. Первые пять умножаются на уверенность профиля.
  genre: 3,
  actor: 2.5,
  director: 2,
  similar: 2.5,
  keyword: 1.5,
  quality: 1.2,
  popularity: 0.5,
  recency: 0.4,
  /** Сглаживание нормализации: меньше вес действий — ближе оценки признаков к нулю. */
  smoothing: 4,
  /** Уверенность = сила / (сила + это число). */
  confidenceHalf: 8,
  /** Ниже этой силы подборка считается смешанной, а не персональной. */
  personalStrength: 12,
  maxSeeds: 8,
  maxActors: 5,
  maxDirectors: 3,
  /** Сколько лучших кандидатов получают подробности (актёры, режиссёр, франшиза). */
  enrich: 60,
  listSize: 120,
  minVotes: 40,
  /** Сколько дней «не интересно» убирает название из выдачи. */
  hiddenCooldownDays: 180,
  /** Через сколько часов список пересчитывается, даже если пользователь ничего не менял. */
  maxAgeHours: 12,
  collectionsMaxAgeHours: 1,
  /** Как часто можно принудительно пересчитывать. */
  refreshCooldownSeconds: 30,
  /** Запросов в TMDB за один пересчёт (ответы из кэша не считаются). */
  requestBudget: 120,
  concurrency: 8,
};

export type Weights = typeof DEFAULT_WEIGHTS;
export type Params = typeof DEFAULT_PARAMS;
export interface Config {
  weights: Weights;
  params: Params;
}

/** Значения из базы поверх значений по умолчанию; всё, что не число, игнорируется. */
export function mergeConfig(rows: { key: string; value: unknown }[] = []): Config {
  const config: Config = {
    weights: { ...DEFAULT_WEIGHTS, rating: { ...DEFAULT_WEIGHTS.rating } },
    params: { ...DEFAULT_PARAMS },
  };
  const assign = (target: Record<string, unknown>, value: unknown) => {
    if (!value || typeof value !== "object") return;
    for (const [k, v] of Object.entries(value)) {
      if (!(k in target)) continue;
      if (typeof target[k] === "number" && typeof v === "number" && Number.isFinite(v)) target[k] = v;
      else if (typeof target[k] === "object") assign(target[k] as Record<string, unknown>, v);
    }
  };
  for (const row of rows) {
    if (row.key === "weights") assign(config.weights as unknown as Record<string, unknown>, row.value);
    if (row.key === "params") assign(config.params as unknown as Record<string, unknown>, row.value);
  }
  return config;
}
