import { DEMO_MODE, demoMovieById, demoMovies, demoPage, demoSearch } from "./demo";
import { appMediaId } from "./media";
import type { Movie, MoviePage } from "./types";

type TmdbMovie = {
  id: number;
  title?: string;
  name?: string;
  overview?: string | null;
  poster_path?: string | null;
  backdrop_path?: string | null;
  release_date?: string | null;
  first_air_date?: string | null;
  vote_average?: number | null;
  runtime?: number | null;
  episode_run_time?: number[] | null;
  genres?: { id: number; name: string }[] | null;
};

type TmdbPage = {
  page: number;
  results: TmdbMovie[];
  total_pages: number;
};

function mapMovie(raw: TmdbMovie, series = false): Movie {
  return {
    id: appMediaId(series ? "tv" : "movie", raw.id),
    title: raw.title ?? raw.name ?? "Untitled",
    overview: raw.overview ?? null,
    posterPath: raw.poster_path ?? null,
    backdropPath: raw.backdrop_path ?? null,
    releaseDate: raw.release_date ?? raw.first_air_date ?? null,
    voteAverage: raw.vote_average ?? null,
    runtime: raw.runtime ?? raw.episode_run_time?.[0] ?? null,
    genres: raw.genres ?? null,
  };
}

function mapPage(raw: TmdbPage, series = false): MoviePage {
  return {
    page: raw.page,
    results: (raw.results ?? []).map((m) => mapMovie(m, series)),
    totalPages: raw.total_pages,
  };
}

function proxyBase(): string {
  const base = process.env.NEXT_PUBLIC_TMDB_PROXY_URL?.replace(/\/$/, "");
  if (!base) throw new Error("NEXT_PUBLIC_TMDB_PROXY_URL is not set");
  return base;
}

function authHeaders(): HeadersInit {
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? "";
  return {
    Accept: "application/json",
    apikey: key,
    Authorization: `Bearer ${key}`,
  };
}

async function tmdbGet<T>(path: string, params: Record<string, string | number | undefined> = {}): Promise<T> {
  const url = new URL(`${proxyBase()}${path.startsWith("/") ? path : `/${path}`}`);
  url.searchParams.set("language", "en-US");
  for (const [k, v] of Object.entries(params)) {
    if (v !== undefined && v !== "") url.searchParams.set(k, String(v));
  }
  const res = await fetch(url, { headers: authHeaders(), next: { revalidate: 3600 } });
  if (!res.ok) {
    throw new Error(`Catalog error ${res.status}`);
  }
  return res.json() as Promise<T>;
}

export async function trending(page = 1, series = false): Promise<MoviePage> {
  if (DEMO_MODE) {
    const list = demoMovies.filter((m) => (series ? m.id < 0 : m.id > 0));
    return demoPage(series ? list : list.slice(0, 10), page);
  }
  const kind = series ? "tv" : "movie";
  const raw = await tmdbGet<TmdbPage>(`/trending/${kind}/week`, { page });
  return mapPage(raw, series);
}

export async function search(query: string, page = 1, series = false): Promise<MoviePage> {
  if (DEMO_MODE) return demoPage(demoSearch(query, series), page);
  const kind = series ? "tv" : "movie";
  const raw = await tmdbGet<TmdbPage>(`/search/${kind}`, { query, page, include_adult: "false" });
  return mapPage(raw, series);
}

export async function details(id: number): Promise<Movie> {
  if (DEMO_MODE) {
    const movie = demoMovieById(id);
    if (!movie) throw new Error("Not found");
    return movie;
  }
  const series = id < 0;
  const path = series ? `/tv/${Math.abs(id)}` : `/movie/${id}`;
  const raw = await tmdbGet<TmdbMovie>(path, {
    append_to_response: "credits",
  });
  return mapMovie(raw, series);
}

export async function discover(opts: {
  series?: boolean;
  page?: number;
  sort?: string;
  with_genres?: string;
  "vote_average.gte"?: number;
  "vote_count.gte"?: number;
  "primary_release_date.gte"?: string;
  "primary_release_date.lte"?: string;
  "first_air_date.gte"?: string;
  "first_air_date.lte"?: string;
  with_original_language?: string;
  "with_runtime.lte"?: number;
}): Promise<MoviePage> {
  if (DEMO_MODE) {
    const series = opts.series ?? false;
    let list = demoMovies.filter((m) => (series ? m.id < 0 : m.id > 0));
    if (opts.sort?.includes("vote_average")) {
      list = [...list].sort((a, b) => (b.voteAverage ?? 0) - (a.voteAverage ?? 0));
    } else if (opts.sort?.includes("primary_release_date") || opts.sort?.includes("first_air_date")) {
      list = [...list].sort((a, b) => (b.releaseDate ?? "").localeCompare(a.releaseDate ?? ""));
    }
    return demoPage(list, opts.page ?? 1);
  }
  const series = opts.series ?? false;
  const kind = series ? "tv" : "movie";
  const { series: _s, ...params } = opts;
  const raw = await tmdbGet<TmdbPage>(`/discover/${kind}`, {
    include_adult: "false",
    sort_by: opts.sort ?? "popularity.desc",
    page: opts.page ?? 1,
    ...params,
  });
  return mapPage(raw, series);
}
