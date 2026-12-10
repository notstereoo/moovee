import { DEMO_MODE, demoMovieById, demoMovies, demoPage, demoSearch } from "./demo";
import { appMediaId } from "./media";
import type { Credit, Movie, MoviePage, Person } from "./types";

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

type TmdbCredits = {
  cast?: {
    id: number;
    name: string;
    character?: string;
    profile_path?: string | null;
    known_for_department?: string;
  }[];
  crew?: {
    id: number;
    name: string;
    job?: string;
    department?: string;
    profile_path?: string | null;
  }[];
};

function mapCredits(raw: TmdbCredits | undefined): { cast: Credit[]; crew: Credit[] } {
  return {
    cast: (raw?.cast ?? []).map((p) => ({
      id: p.id,
      name: p.name,
      character: p.character ?? null,
      profilePath: p.profile_path ?? null,
      department: p.known_for_department ?? "Acting",
    })),
    crew: (raw?.crew ?? []).map((p) => ({
      id: p.id,
      name: p.name,
      job: p.job ?? null,
      department: p.department ?? null,
      profilePath: p.profile_path ?? null,
    })),
  };
}

export async function details(id: number): Promise<Movie> {
  const { movie } = await detailsWithCredits(id);
  return movie;
}

/** Один запрос TMDB: фильм + credits (append_to_response). */
export async function detailsWithCredits(
  id: number,
): Promise<{ movie: Movie; cast: Credit[]; crew: Credit[] }> {
  if (DEMO_MODE) {
    const movie = demoMovieById(id);
    if (!movie) throw new Error("Not found");
    return {
      movie,
      cast: [
        {
          id: 1,
          name: "Demo Actor",
          character: "Lead",
          profilePath: null,
          department: "Acting",
        },
      ],
      crew: [
        { id: 2, name: "Demo Director", job: "Director", profilePath: null, department: "Directing" },
      ],
    };
  }
  const series = id < 0;
  const path = series ? `/tv/${Math.abs(id)}` : `/movie/${id}`;
  const raw = await tmdbGet<TmdbMovie & { credits?: TmdbCredits }>(path, {
    append_to_response: "credits",
  });
  const mapped = mapCredits(raw.credits);
  return { movie: mapMovie(raw, series), ...mapped };
}

export async function credits(id: number): Promise<{ cast: Credit[]; crew: Credit[] }> {
  const { cast, crew } = await detailsWithCredits(id);
  return { cast, crew };
}

type TmdbPerson = {
  id: number;
  name: string;
  biography?: string | null;
  profile_path?: string | null;
  known_for_department?: string | null;
  birthday?: string | null;
  place_of_birth?: string | null;
};

export async function personDetails(id: number): Promise<Person> {
  if (DEMO_MODE) {
    return {
      id,
      name: "Demo Person",
      biography: "Demo biography for offline preview.",
      profilePath: null,
      knownForDepartment: "Acting",
      birthday: null,
      placeOfBirth: null,
    };
  }
  const raw = await tmdbGet<TmdbPerson>(`/person/${id}`);
  return {
    id: raw.id,
    name: raw.name,
    biography: raw.biography ?? null,
    profilePath: raw.profile_path ?? null,
    knownForDepartment: raw.known_for_department ?? null,
    birthday: raw.birthday ?? null,
    placeOfBirth: raw.place_of_birth ?? null,
  };
}

export async function personCredits(id: number): Promise<Movie[]> {
  if (DEMO_MODE) return demoMovies.slice(0, 6);
  const raw = await tmdbGet<{
    cast?: TmdbMovie[];
    crew?: TmdbMovie[];
  }>(`/person/${id}/combined_credits`);
  const seen = new Set<number>();
  const out: Movie[] = [];
  for (const item of [...(raw.cast ?? []), ...(raw.crew ?? [])]) {
    const series = Boolean(item.name && !item.title);
    const mapped = mapMovie(item, series);
    if (seen.has(mapped.id)) continue;
    seen.add(mapped.id);
    out.push(mapped);
    if (out.length >= 40) break;
  }
  return out;
}

export async function searchPeople(
  query: string,
  page = 1,
): Promise<{ page: number; results: Person[]; totalPages: number }> {
  if (DEMO_MODE) {
    return {
      page: 1,
      results: query
        ? [{ id: 1, name: query, biography: null, profilePath: null, knownForDepartment: "Acting", birthday: null, placeOfBirth: null }]
        : [],
      totalPages: 1,
    };
  }
  const raw = await tmdbGet<{
    page: number;
    total_pages: number;
    results: TmdbPerson[];
  }>("/search/person", { query, page, include_adult: "false" });
  return {
    page: raw.page,
    totalPages: raw.total_pages,
    results: (raw.results ?? []).map((p) => ({
      id: p.id,
      name: p.name,
      biography: null,
      profilePath: p.profile_path ?? null,
      knownForDepartment: p.known_for_department ?? null,
      birthday: null,
      placeOfBirth: null,
    })),
  };
}

function isoDayOffset(days: number): string {
  const d = new Date();
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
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
    if (opts.with_genres) {
      const ids = new Set(opts.with_genres.split(",").map((x) => Number(x)));
      list = list.filter((m) => m.genres?.some((g) => ids.has(g.id)));
    }
    if (opts.sort?.includes("vote_average")) {
      list = [...list].sort((a, b) => (b.voteAverage ?? 0) - (a.voteAverage ?? 0));
    } else if (opts.sort?.includes("primary_release_date") || opts.sort?.includes("first_air_date")) {
      list = [...list].sort((a, b) => (b.releaseDate ?? "").localeCompare(a.releaseDate ?? ""));
    }
    if (opts["with_runtime.lte"]) {
      list = list.filter((m) => (m.runtime ?? 0) > 0 && (m.runtime ?? 999) <= (opts["with_runtime.lte"] as number));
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

/** Готовые ряды Home — те же условия, что на iOS FeedSection. */
export async function homeCatalog(series: boolean): Promise<{
  trending: Movie[];
  newest: Movie[];
  topRated: Movie[];
  soonOrAnime: Movie[];
  gems: Movie[];
  shortOrExtra: Movie[];
}> {
  const dateKey = series ? "first_air_date" : "primary_release_date";
  const today = isoDayOffset(0);
  const newFrom = isoDayOffset(series ? -90 : -60);
  const soonFrom = isoDayOffset(1);
  const soonTo = isoDayOffset(120);

  const [trendPage, newest, topRated, soonOrAnime, gems, shortOrExtra] = await Promise.all([
    trending(1, series),
    discover({
      series,
      sort: `${dateKey}.desc`,
      [`${dateKey}.gte`]: newFrom,
      [`${dateKey}.lte`]: today,
    }),
    discover({
      series,
      sort: "vote_average.desc",
      "vote_count.gte": series ? 150 : 5000,
    }),
    series
      ? discover({
          series: true,
          with_genres: "16",
          with_original_language: "ja",
          sort: "vote_average.desc",
          "vote_count.gte": 300,
        })
      : discover({
          series: false,
          sort: "popularity.desc",
          "primary_release_date.gte": soonFrom,
          "primary_release_date.lte": soonTo,
        }),
    discover({
      series,
      sort: "vote_average.desc",
      "vote_average.gte": series ? 8.0 : 7.6,
      "vote_count.gte": series ? 200 : 600,
    }),
    series
      ? discover({
          series: true,
          with_original_language: "ko",
          sort: "popularity.desc",
          "vote_count.gte": 100,
        })
      : discover({
          series: false,
          sort: "vote_average.desc",
          "with_runtime.lte": 90,
          "vote_count.gte": 1500,
        }),
  ]);

  return {
    trending: trendPage.results.slice(0, 12),
    newest: newest.results.slice(0, 12),
    topRated: topRated.results.slice(0, 12),
    soonOrAnime: soonOrAnime.results.slice(0, 12),
    gems: gems.results.slice(0, 12),
    shortOrExtra: shortOrExtra.results.slice(0, 12),
  };
}
