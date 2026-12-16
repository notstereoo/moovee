import { unstable_cache } from "next/cache";
import { DEMO_MODE, demoMovieById, demoMovies, demoPage, demoSearch } from "./demo";
import { appMediaId } from "./media";
import type {
  Credit,
  Episode,
  Franchise,
  Movie,
  MoviePage,
  Person,
  SeasonDetail,
  SeasonSummary,
  TitleExtras,
  TitleImage,
  TitleVideo,
  WatchProvider,
  WatchProviders,
} from "./types";

type TmdbMovie = {
  id: number;
  title?: string;
  name?: string;
  overview?: string | null;
  tagline?: string | null;
  poster_path?: string | null;
  backdrop_path?: string | null;
  release_date?: string | null;
  first_air_date?: string | null;
  vote_average?: number | null;
  runtime?: number | null;
  episode_run_time?: number[] | null;
  genres?: { id: number; name: string }[] | null;
  genre_ids?: number[] | null;
  belongs_to_collection?: { id: number; name: string } | null;
  seasons?: {
    season_number?: number;
    name?: string;
    overview?: string | null;
    episode_count?: number;
    air_date?: string | null;
    poster_path?: string | null;
    vote_average?: number | null;
  }[];
};

type TmdbPage = {
  page: number;
  results: TmdbMovie[];
  total_pages: number;
};

function mapMovie(raw: TmdbMovie, series = false): Movie {
  const genres =
    raw.genres ??
    (raw.genre_ids?.length
      ? raw.genre_ids.map((id) => ({ id, name: String(id) }))
      : null);
  return {
    id: appMediaId(series ? "tv" : "movie", raw.id),
    title: raw.title ?? raw.name ?? "Untitled",
    overview: raw.overview ?? null,
    posterPath: raw.poster_path ?? null,
    backdropPath: raw.backdrop_path ?? null,
    releaseDate: raw.release_date ?? raw.first_air_date ?? null,
    voteAverage: raw.vote_average ?? null,
    runtime: raw.runtime ?? raw.episode_run_time?.[0] ?? null,
    genres,
    tagline: raw.tagline ?? null,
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

function mapPersonSummary(p: TmdbPerson): Person {
  return {
    id: p.id,
    name: p.name,
    biography: null,
    profilePath: p.profile_path ?? null,
    knownForDepartment: p.known_for_department ?? null,
    birthday: null,
    placeOfBirth: null,
  };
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
    results: (raw.results ?? []).map(mapPersonSummary),
  };
}

export async function popularPeople(
  page = 1,
): Promise<{ page: number; results: Person[]; totalPages: number }> {
  if (DEMO_MODE) {
    return {
      page: 1,
      results: [
        { id: 6193, name: "Leonardo DiCaprio", biography: null, profilePath: null, knownForDepartment: "Acting", birthday: null, placeOfBirth: null },
        { id: 287, name: "Brad Pitt", biography: null, profilePath: null, knownForDepartment: "Acting", birthday: null, placeOfBirth: null },
      ],
      totalPages: 1,
    };
  }
  const raw = await tmdbGet<{
    page: number;
    total_pages: number;
    results: TmdbPerson[];
  }>("/person/popular", { page });
  return {
    page: raw.page,
    totalPages: raw.total_pages,
    results: (raw.results ?? []).map(mapPersonSummary),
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
  "with_runtime.gte"?: number;
  "with_runtime.lte"?: number;
  with_cast?: number | string;
  certification_country?: string;
  "certification.lte"?: string;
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

async function loadHomeCatalog(series: boolean): Promise<{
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

/** Готовые ряды Home — те же условия, что на iOS FeedSection. Кэш 1ч. */
export function homeCatalog(series: boolean) {
  return unstable_cache(
    () => loadHomeCatalog(series),
    ["home-catalog", series ? "tv" : "movie"],
    { revalidate: 3600 },
  )();
}

type TmdbVideo = {
  key: string;
  name: string;
  site?: string;
  type?: string;
  official?: boolean;
  iso_639_1?: string | null;
  published_at?: string | null;
};

type TmdbImage = {
  file_path: string;
  width?: number;
  height?: number;
};

type TmdbProvider = {
  provider_id: number;
  provider_name: string;
  logo_path?: string | null;
};

type TmdbExtrasRaw = TmdbMovie & {
  videos?: { results?: TmdbVideo[] };
  images?: { backdrops?: TmdbImage[]; posters?: TmdbImage[] };
  similar?: TmdbPage;
  recommendations?: TmdbPage;
  "watch/providers"?: {
    results?: Record<
      string,
      {
        link?: string | null;
        flatrate?: TmdbProvider[];
        rent?: TmdbProvider[];
        buy?: TmdbProvider[];
      }
    >;
  };
  release_dates?: {
    results?: { iso_3166_1: string; release_dates?: { certification?: string | null }[] }[];
  };
  content_ratings?: {
    results?: { iso_3166_1: string; rating?: string | null }[];
  };
};

function mapProvider(p: TmdbProvider): WatchProvider {
  return {
    id: p.provider_id,
    name: p.provider_name,
    logoPath: p.logo_path ?? null,
  };
}

function pickTrailer(videos: TmdbVideo[]): TitleVideo | null {
  const youtube = videos.filter((v) => v.site === "YouTube" && v.key);
  function best(type: string): TitleVideo | null {
    const ranked = youtube
      .filter((v) => v.type === type)
      .sort((a, b) => {
        if (Boolean(a.official) !== Boolean(b.official)) return a.official ? -1 : 1;
        const aEn = a.iso_639_1 === "en" || a.iso_639_1 == null;
        const bEn = b.iso_639_1 === "en" || b.iso_639_1 == null;
        if (aEn !== bEn) return aEn ? -1 : 1;
        return (b.published_at ?? "").localeCompare(a.published_at ?? "");
      });
    const hit = ranked[0];
    if (!hit) return null;
    return {
      key: hit.key,
      name: hit.name,
      type: hit.type ?? type,
      official: Boolean(hit.official),
      language: hit.iso_639_1 ?? null,
      publishedAt: hit.published_at ?? null,
    };
  }
  return best("Trailer") ?? best("Teaser");
}

function pickCertification(
  region: string,
  releases: TmdbExtrasRaw["release_dates"],
  ratings: TmdbExtrasRaw["content_ratings"],
): string | null {
  if (ratings?.results?.length) {
    const hit =
      ratings.results.find((r) => r.iso_3166_1 === region) ??
      ratings.results.find((r) => r.iso_3166_1 === "US");
    if (hit?.rating) return hit.rating;
  }
  if (releases?.results?.length) {
    for (const code of [region, "US"]) {
      const country = releases.results.find((r) => r.iso_3166_1 === code);
      if (!country) continue;
      const cert = (country.release_dates ?? [])
        .map((d) => d.certification ?? "")
        .find((c) => c.length > 0);
      if (cert) return cert;
    }
  }
  return null;
}

/** Лёгкие факты для карточки Discover: runtime/genres/cert без images/similar. */
export async function titleCardFacts(
  id: number,
  region = "US",
): Promise<{
  runtime: number | null;
  genres: { id: number; name: string }[];
  certification: string | null;
}> {
  if (DEMO_MODE) {
    const movie = demoMovieById(id);
    return {
      runtime: movie?.runtime ?? null,
      genres: movie?.genres ?? [],
      certification: movie ? "R" : null,
    };
  }
  const series = id < 0;
  const path = series ? `/tv/${Math.abs(id)}` : `/movie/${id}`;
  const append = series ? "content_ratings" : "release_dates";
  const raw = await tmdbGet<
    TmdbMovie & {
      release_dates?: TmdbExtrasRaw["release_dates"];
      content_ratings?: TmdbExtrasRaw["content_ratings"];
    }
  >(path, { append_to_response: append });
  const movie = mapMovie(raw, series);
  return {
    runtime: movie.runtime,
    genres: movie.genres ?? [],
    certification: pickCertification(region, raw.release_dates, raw.content_ratings),
  };
}

function mapImage(img: TmdbImage): TitleImage {
  return {
    path: img.file_path,
    width: img.width ?? 0,
    height: img.height ?? 0,
  };
}

function mapProviders(
  raw: TmdbExtrasRaw["watch/providers"],
  region: string,
): WatchProviders | null {
  const results = raw?.results;
  if (!results) return null;
  const regionData = results[region] ?? results.US;
  if (!regionData) return null;
  const out: WatchProviders = {
    link: regionData.link ?? null,
    stream: (regionData.flatrate ?? []).map(mapProvider),
    rent: (regionData.rent ?? []).map(mapProvider),
    buy: (regionData.buy ?? []).map(mapProvider),
  };
  if (!out.stream.length && !out.rent.length && !out.buy.length) return null;
  return out;
}

function mapSeasons(raw: TmdbMovie["seasons"]): SeasonSummary[] {
  return (raw ?? [])
    .filter((s) => (s.season_number ?? 0) > 0)
    .map((s) => ({
      number: s.season_number ?? 0,
      name: s.name ?? `Season ${s.season_number}`,
      overview: s.overview ?? null,
      episodeCount: s.episode_count ?? 0,
      airDate: s.air_date ?? null,
      posterPath: s.poster_path ?? null,
      voteAverage: s.vote_average ?? null,
    }));
}

/** Extras для страницы фильма: трейлер, провайдеры, кадры, similar и т.д. */
export async function titleExtras(id: number, region = "US"): Promise<TitleExtras> {
  if (DEMO_MODE) {
    const movie = demoMovieById(id);
    return {
      trailer: movie ? { key: "dQw4w9WgXcQ", name: "Trailer", type: "Trailer", official: true, language: "en", publishedAt: null } : null,
      certification: movie ? "R" : null,
      tagline: movie?.title ? `Demo tagline for ${movie.title}` : null,
      providers: {
        link: null,
        stream: [{ id: 8, name: "Netflix", logoPath: null }],
        rent: [],
        buy: [],
      },
      backdrops: movie?.backdropPath
        ? [{ path: movie.backdropPath, width: 1280, height: 720 }]
        : [],
      posters: movie?.posterPath ? [{ path: movie.posterPath, width: 500, height: 750 }] : [],
      similar: demoMovies.filter((m) => m.id !== id).slice(0, 8),
      recommendations: demoMovies.filter((m) => m.id !== id).slice(2, 10),
      seasons:
        id < 0
          ? [
              {
                number: 1,
                name: "Season 1",
                overview: "Demo season",
                episodeCount: 8,
                airDate: "2020-01-01",
                posterPath: movie?.posterPath ?? null,
                voteAverage: 8.1,
              },
            ]
          : [],
      franchise: null,
    };
  }

  const series = id < 0;
  const path = series ? `/tv/${Math.abs(id)}` : `/movie/${id}`;
  // Без images — они тяжёлые; кадры грузит TitleStills отдельно.
  const append = series
    ? "videos,similar,recommendations,watch/providers,content_ratings"
    : "videos,similar,recommendations,watch/providers,release_dates";

  const raw = await tmdbGet<TmdbExtrasRaw>(path, {
    append_to_response: append,
    include_video_language: "en,null",
  });

  const similar = (raw.similar?.results ?? [])
    .filter((m) => m.poster_path)
    .map((m) => mapMovie(m, Boolean(m.name && !m.title)));
  const recommendations = (raw.recommendations?.results ?? [])
    .filter((m) => m.poster_path)
    .map((m) => mapMovie(m, Boolean(m.name && !m.title)));

  return {
    trailer: pickTrailer(raw.videos?.results ?? []),
    certification: pickCertification(region, raw.release_dates, raw.content_ratings),
    tagline: raw.tagline?.trim() ? raw.tagline : null,
    providers: mapProviders(raw["watch/providers"], region),
    backdrops: [],
    posters: [],
    similar: similar.slice(0, 12),
    recommendations: recommendations.slice(0, 12),
    seasons: series ? mapSeasons(raw.seasons) : [],
    franchise: raw.belongs_to_collection
      ? { id: raw.belongs_to_collection.id, name: raw.belongs_to_collection.name }
      : null,
  };
}

/** Только кадры — для ленивой галереи на title page. */
export async function titleBackdropPaths(id: number): Promise<string[]> {
  if (DEMO_MODE) {
    const movie = demoMovieById(id);
    return movie?.backdropPath ? [movie.backdropPath] : [];
  }
  const series = id < 0;
  const path = series ? `/tv/${Math.abs(id)}/images` : `/movie/${id}/images`;
  const raw = await tmdbGet<{ backdrops?: TmdbImage[] }>(path, {
    include_image_language: "en,null",
  });
  return (raw.backdrops ?? [])
    .map((img) => img.file_path)
    .filter(Boolean)
    .slice(0, 20);
}

export async function collectionParts(collectionId: number): Promise<Franchise> {
  if (DEMO_MODE) {
    return {
      id: collectionId,
      name: "Demo Franchise",
      parts: demoMovies.slice(0, 4),
    };
  }
  const raw = await tmdbGet<{
    id: number;
    name: string;
    parts?: TmdbMovie[];
  }>(`/collection/${collectionId}`);
  const parts = (raw.parts ?? [])
    .map((m) => mapMovie(m, false))
    .sort((a, b) => (a.releaseDate ?? "9999").localeCompare(b.releaseDate ?? "9999"));
  return { id: raw.id, name: raw.name, parts };
}

export async function seasonDetails(tvId: number, seasonNumber: number): Promise<SeasonDetail> {
  const abs = Math.abs(tvId);
  if (DEMO_MODE) {
    return {
      id: seasonNumber,
      name: `Season ${seasonNumber}`,
      overview: "Demo season overview",
      seasonNumber,
      episodes: Array.from({ length: 5 }, (_, i) => ({
        id: i + 1,
        name: `Episode ${i + 1}`,
        overview: "Demo episode",
        airDate: null,
        episodeNumber: i + 1,
        runtime: 45,
        stillPath: null,
        voteAverage: 7.5,
        voteCount: 10,
      })),
    };
  }
  const raw = await tmdbGet<{
    id: number;
    name: string;
    overview?: string | null;
    season_number: number;
    episodes?: {
      id: number;
      name: string;
      overview?: string | null;
      air_date?: string | null;
      episode_number: number;
      runtime?: number | null;
      still_path?: string | null;
      vote_average?: number | null;
      vote_count?: number | null;
    }[];
  }>(`/tv/${abs}/season/${seasonNumber}`);
  return {
    id: raw.id,
    name: raw.name,
    overview: raw.overview ?? null,
    seasonNumber: raw.season_number,
    episodes: (raw.episodes ?? []).map(
      (e): Episode => ({
        id: e.id,
        name: e.name,
        overview: e.overview ?? null,
        airDate: e.air_date ?? null,
        episodeNumber: e.episode_number,
        runtime: e.runtime ?? null,
        stillPath: e.still_path ?? null,
        voteAverage: e.vote_average ?? null,
        voteCount: e.vote_count ?? null,
      }),
    ),
  };
}
