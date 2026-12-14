// Доступ к TMDB с общим кэшем, ограничением параллельности и бюджетом запросов на один пересчёт.

import type { Details, Filmography, MediaType, Person, Summary, TitleRef } from "./types.ts";
import { titleKey } from "./types.ts";

export interface CacheEntry {
  payload: unknown;
  fetchedAt: number;
}

export interface Cache {
  getMany(keys: string[]): Promise<Map<string, CacheEntry>>;
  put(key: string, payload: unknown): Promise<void>;
}

/** Запрос к TMDB: путь и параметры, ответ — разобранный JSON. Ошибка — исключение. */
export type FetchJSON = (path: string, params: Record<string, string>) => Promise<unknown>;

const HOUR = 3_600_000;
const TTL = { details: 7 * 24 * HOUR, person: 3 * 24 * HOUR, list: 12 * HOUR };

/** Жанры фильмов и сериалов в TMDB нумеруются по-разному: сводим составные жанры сериалов к общим. */
const GENRE_ALIASES: Record<number, number[]> = { 10759: [28, 12], 10765: [878, 14], 10768: [10752] };
/** Обратное соответствие — для запросов /discover/tv. */
export const TV_GENRES: Record<number, number> = { 28: 10759, 12: 10759, 878: 10765, 14: 10765, 10752: 10768 };

export function canonicalGenres(ids: number[]): number[] {
  return [...new Set(ids.flatMap((g) => GENRE_ALIASES[g] ?? [g]))];
}

// deno-lint-ignore no-explicit-any
type Raw = any;

export function summary(raw: Raw, type: MediaType): Summary | null {
  const title = raw?.title ?? raw?.name;
  if (!raw?.id || !title || raw.adult) return null;
  return {
    type,
    id: raw.id,
    title,
    posterPath: raw.poster_path ?? null,
    backdropPath: raw.backdrop_path ?? null,
    date: raw.release_date || raw.first_air_date || null,
    vote: raw.vote_average ?? 0,
    votes: raw.vote_count ?? 0,
    popularity: raw.popularity ?? 0,
    genres: canonicalGenres(raw.genre_ids ?? (raw.genres ?? []).map((g: Raw) => g.id)),
  };
}

const list = (raw: Raw, type: MediaType): Summary[] =>
  (raw?.results ?? []).map((r: Raw) => summary(r, type)).filter((s: Summary | null) => s !== null);

const person = (raw: Raw): Person => ({ id: raw.id, name: raw.name });

export function parseDetails(raw: Raw, type: MediaType): Details | null {
  const base = summary(raw, type);
  if (!base) return null;
  const directors = type === "movie"
    ? (raw.credits?.crew ?? []).filter((c: Raw) => c.job === "Director")
    : (raw.created_by ?? []);
  return {
    ...base,
    cast: (raw.credits?.cast ?? []).slice(0, 8).map(person),
    directors: directors.slice(0, 3).map(person),
    keywords: (raw.keywords?.keywords ?? raw.keywords?.results ?? []).slice(0, 20).map((k: Raw) => k.id),
    franchise: raw.belongs_to_collection?.id ?? null,
    recommendations: list(raw.recommendations, type).slice(0, 20),
    similar: list(raw.similar, type).slice(0, 20),
  };
}

/** Фильмография человека: настоящие роли и режиссура, без появлений «в роли самого себя» и эпизодов. */
export function parseFilmography(raw: Raw): Filmography {
  const toSummary = (r: Raw) => (r.media_type === "movie" || r.media_type === "tv" ? summary(r, r.media_type) : null);
  const acted = (raw?.cast ?? [])
    .filter((r: Raw) => !/\b(self|himself|herself|themselves)\b/i.test(r.character ?? ""))
    .filter((r: Raw) => (r.media_type === "tv" ? (r.episode_count ?? 0) >= 3 : (r.order ?? 0) <= 10))
    .map(toSummary);
  const directed = (raw?.crew ?? []).filter((r: Raw) => r.job === "Director" || r.job === "Creator").map(toSummary);
  const clean = (items: (Summary | null)[]) => {
    const unique = new Map(items.filter((s) => s !== null).map((s) => [titleKey(s!), s!]));
    return [...unique.values()].sort((a, b) => b.votes - a.votes).slice(0, 40);
  };
  return { acted: clean(acted), directed: clean(directed) };
}

export class Catalog {
  private fetchJSON: FetchJSON;
  private cache: Cache;
  private now: () => number;
  private remaining: number;
  private concurrency: number;
  private running = 0;
  private waiting: (() => void)[] = [];
  /** Сколько запросов ушло в TMDB и сколько из них не удалось — чтобы отличить «пусто» от «каталог лежит». */
  requests = 0;
  failures = 0;

  constructor(fetchJSON: FetchJSON, cache: Cache, options: { budget: number; concurrency: number; now?: () => number }) {
    this.fetchJSON = fetchJSON;
    this.cache = cache;
    this.remaining = options.budget;
    this.concurrency = options.concurrency;
    this.now = options.now ?? Date.now;
  }

  /** Подробности нескольких названий: кэш читается одним запросом, недостающее — параллельно. */
  async detailsMany(refs: TitleRef[], maxFetch = Infinity): Promise<Map<string, Details>> {
    const unique = [...new Map(refs.map((r) => [titleKey(r), r])).values()];
    const cached = await this.safeGet(unique.map((r) => `details:${titleKey(r)}`));
    const result = new Map<string, Details>();
    let fetched = 0;
    const jobs: Promise<void>[] = [];
    for (const ref of unique) {
      const key = `details:${titleKey(ref)}`;
      const entry = cached.get(key);
      if (entry && this.now() - entry.fetchedAt < TTL.details) {
        result.set(titleKey(ref), entry.payload as Details);
        continue;
      }
      if (fetched >= maxFetch) {
        if (entry) result.set(titleKey(ref), entry.payload as Details);
        continue;
      }
      fetched++;
      jobs.push(
        this.load(key, entry, `/${ref.type}/${ref.id}`, { append_to_response: "credits,keywords,recommendations,similar" }, (raw) =>
          parseDetails(raw, ref.type)).then((d) => {
            if (d) result.set(titleKey(ref), d);
          }),
      );
    }
    await Promise.all(jobs);
    return result;
  }

  async filmography(personID: number): Promise<Filmography> {
    const empty = { acted: [], directed: [] };
    return (await this.cached(`person:${personID}`, TTL.person, `/person/${personID}/combined_credits`, {}, parseFilmography)) ?? empty;
  }

  async list(type: MediaType, path: string, params: Record<string, string> = {}): Promise<Summary[]> {
    const key = `list:${path}?${new URLSearchParams(params).toString()}`;
    return (await this.cached(key, TTL.list, path, params, (raw) => list(raw, type))) ?? [];
  }

  private async cached<T>(
    key: string, ttl: number, path: string, params: Record<string, string>, parse: (raw: unknown) => T | null,
  ): Promise<T | null> {
    const entry = (await this.safeGet([key])).get(key);
    if (entry && this.now() - entry.fetchedAt < ttl) return entry.payload as T;
    return this.load(key, entry, path, params, parse);
  }

  private async load<T>(
    key: string, stale: CacheEntry | undefined, path: string, params: Record<string, string>,
    parse: (raw: unknown) => T | null,
  ): Promise<T | null> {
    const fallback = (stale?.payload as T | undefined) ?? null;
    if (this.remaining <= 0) return fallback;
    this.remaining--;
    await this.acquire();
    try {
      this.requests++;
      const value = parse(await this.fetchJSON(path, { language: "en-US", include_adult: "false", ...params }));
      if (value !== null) await this.cache.put(key, value).catch(() => {});
      return value;
    } catch {
      // Сбой каталога: лучше устаревший ответ, чем пустое место.
      this.failures++;
      return fallback;
    } finally {
      this.release();
    }
  }

  private safeGet(keys: string[]): Promise<Map<string, CacheEntry>> {
    return this.cache.getMany(keys).catch(() => new Map<string, CacheEntry>());
  }

  private async acquire(): Promise<void> {
    if (this.running >= this.concurrency) await new Promise<void>((resolve) => this.waiting.push(resolve));
    else this.running++;
  }

  private release(): void {
    const next = this.waiting.shift();
    if (next) next();
    else this.running--;
  }
}
