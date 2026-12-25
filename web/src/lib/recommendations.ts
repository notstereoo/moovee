import type { SupabaseClient } from "@supabase/supabase-js";
import { appMediaId } from "./media";
import type { Collection, Movie } from "./types";
import { collectionCardStats, type CollectionCardStats } from "./collections";

export type CollectionRailCardData = {
  collection: Collection;
  posters: (string | null)[];
  count: number;
};

export type TasteMode = "popular" | "blend" | "personal";

export type RecommendationReason = {
  type: string;
  name?: string | null;
};

export type RecommendedTitle = {
  movie: Movie;
  reason: RecommendationReason | null;
};

export type RecommendationPage = {
  mode: TasteMode;
  titles: RecommendedTitle[];
  page: number;
  totalPages: number;
  stale: boolean;
};

export type OnboardingStatus = "completed" | "skipped";

export type FavoriteTitleSeed = {
  tmdb_id: number;
  title: string;
  year: string | null;
  poster_path: string | null;
};

export type FavoritePersonSeed = {
  person_id: number;
  name: string;
  profile_path: string | null;
};

export type TitleFeedback = {
  movieId: number;
  hidden: boolean;
  title: string;
  posterPath: string | null;
};

const FAVORITES_LIMIT = 10;
const HIDDEN_DAYS = 14;

export function favoritesLimit() {
  return FAVORITES_LIMIT;
}

export function picksTitle(mode: TasteMode) {
  return mode === "popular" ? "Popular Picks" : "Picks for You";
}

export function reasonCaption(reason: RecommendationReason | null | undefined): string | null {
  if (!reason?.name?.trim()) return null;
  if (reason.type === "similar") return `Like ${reason.name}`;
  if (reason.type === "actor" || reason.type === "director") return reason.name;
  return null;
}

type FeedItem = {
  type: string;
  id: number;
  title: string;
  poster_path?: string | null;
  posterPath?: string | null;
  backdrop_path?: string | null;
  backdropPath?: string | null;
  date?: string | null;
  vote?: number | null;
  reason?: RecommendationReason | null;
};

type FeedDTO = {
  mode: TasteMode;
  items: FeedItem[];
  page: number;
  total_pages?: number;
  totalPages?: number;
  stale?: boolean;
};

function mapFeedItem(item: FeedItem): RecommendedTitle {
  const series = item.type === "tv";
  const poster = item.poster_path ?? item.posterPath ?? null;
  const backdrop = item.backdrop_path ?? item.backdropPath ?? null;
  return {
    movie: {
      id: appMediaId(series ? "tv" : "movie", item.id),
      title: item.title,
      overview: null,
      posterPath: poster,
      backdropPath: backdrop,
      releaseDate: item.date ?? null,
      voteAverage: item.vote ?? null,
      runtime: null,
      genres: null,
    },
    reason: item.reason ?? null,
  };
}

async function invokeRecommend<T>(
  supabase: SupabaseClient,
  body: Record<string, unknown>,
): Promise<T | null> {
  try {
    const { data, error } = await supabase.functions.invoke("recommend", { body });
    if (error || !data) return null;
    return data as T;
  } catch {
    return null;
  }
}

export async function fetchRecommendationTitles(
  supabase: SupabaseClient,
  kind: "picks" | "actors",
  series: boolean,
  page = 1,
  refresh = false,
): Promise<RecommendationPage | null> {
  const action = kind === "actors" ? "actors" : refresh ? "refresh" : "feed";
  const dto = await invokeRecommend<FeedDTO>(supabase, {
    action,
    type: series ? "tv" : "movie",
    page,
    page_size: 50,
  });
  if (!dto?.items) return null;
  return {
    mode: dto.mode ?? "popular",
    titles: dto.items.map(mapFeedItem),
    page: dto.page ?? page,
    totalPages: dto.total_pages ?? dto.totalPages ?? 1,
    stale: Boolean(dto.stale),
  };
}

export async function fetchRecommendedCollectionIds(
  supabase: SupabaseClient,
): Promise<{ id: string; likes: number }[]> {
  type CollectionsDTO = {
    mode: TasteMode;
    items: { id: string; likes?: number }[];
  };
  const dto = await invokeRecommend<CollectionsDTO>(supabase, {
    action: "collections",
    type: "movie",
    page: 1,
    page_size: 24,
  });
  if (!dto?.items?.length || dto.mode === "popular") return [];
  return dto.items.map((i) => ({ id: i.id, likes: i.likes ?? 0 }));
}

export async function fetchTrendingCollectionIds(
  supabase: SupabaseClient,
  limit = 24,
): Promise<{ id: string; likes: number }[]> {
  try {
    const { data, error } = await supabase.rpc("trending_collections", {
      p_limit: limit,
      p_offset: 0,
    });
    if (error || !data) return [];
    return (data as { id: string; likes: number }[]).map((row) => ({
      id: row.id,
      likes: row.likes ?? 0,
    }));
  } catch {
    return [];
  }
}

export async function loadCollectionRailCards(
  supabase: SupabaseClient,
  ids: string[],
  limit = 12,
): Promise<CollectionRailCardData[]> {
  const unique = [...new Set(ids)].slice(0, limit);
  if (!unique.length) return [];

  const { data, error } = await supabase.from("collections").select("*").in("id", unique);
  if (error || !data?.length) return [];

  const byId = new Map((data as Collection[]).map((c) => [c.id, c]));
  const ordered = unique.map((id) => byId.get(id)).filter((c): c is Collection => Boolean(c));
  const stats = await collectionCardStats(supabase, ordered).catch(
    () => ({}) as Record<string, CollectionCardStats>,
  );

  return ordered.map((collection) => ({
    collection,
    posters: stats[collection.id]?.posters ?? [collection.cover_poster_path],
    count: stats[collection.id]?.count ?? 0,
  }));
}

export async function getOnboardingStatus(
  supabase: SupabaseClient,
  userId: string,
): Promise<OnboardingStatus | null> {
  try {
    const { data, error } = await supabase
      .from("onboarding_state")
      .select("status")
      .eq("user_id", userId)
      .maybeSingle();
    if (error || !data) return null;
    const status = data.status as string;
    if (status === "completed" || status === "skipped") return status;
    return null;
  } catch {
    return null;
  }
}

export async function completeOnboarding(
  supabase: SupabaseClient,
  submission: {
    status: OnboardingStatus;
    movies?: FavoriteTitleSeed[] | null;
    actors?: FavoritePersonSeed[] | null;
  },
) {
  const { error } = await supabase.rpc("complete_onboarding", {
    p_status: submission.status,
    p_movies: submission.movies ?? null,
    p_actors: submission.actors ?? null,
  });
  if (error) throw new Error(error.message || "Could not save onboarding");
}

export async function loadCurrentFavorites(
  supabase: SupabaseClient,
  userId: string,
): Promise<{ movies: FavoriteTitleSeed[]; actors: FavoritePersonSeed[] }> {
  const [moviesRes, actorsRes] = await Promise.all([
    supabase
      .from("favorite_movies")
      .select("tmdb_id, media(title, year, poster_path)")
      .eq("user_id", userId)
      .order("position", { ascending: true }),
    supabase
      .from("favorite_actors")
      .select("person_id, people(name, profile_path)")
      .eq("user_id", userId)
      .order("position", { ascending: true }),
  ]);

  const movies: FavoriteTitleSeed[] = (moviesRes.data ?? []).map((row) => {
    const mediaRaw = row.media as
      | { title: string; year: string | null; poster_path: string | null }
      | { title: string; year: string | null; poster_path: string | null }[]
      | null;
    const media = Array.isArray(mediaRaw) ? mediaRaw[0] ?? null : mediaRaw;
    return {
      tmdb_id: row.tmdb_id as number,
      title: media?.title ?? "Untitled",
      year: media?.year ?? null,
      poster_path: media?.poster_path ?? null,
    };
  });

  const actors: FavoritePersonSeed[] = (actorsRes.data ?? []).map((row) => {
    const peopleRaw = row.people as
      | { name: string; profile_path: string | null }
      | { name: string; profile_path: string | null }[]
      | null;
    const people = Array.isArray(peopleRaw) ? peopleRaw[0] ?? null : peopleRaw;
    return {
      person_id: row.person_id as number,
      name: people?.name ?? "Unknown",
      profile_path: people?.profile_path ?? null,
    };
  });

  return { movies, actors };
}

export async function setTitleFeedback(
  supabase: SupabaseClient,
  feedback: TitleFeedback,
) {
  const series = feedback.movieId < 0;
  const { error } = await supabase.rpc("set_title_feedback", {
    p_media_type: series ? "tv" : "movie",
    p_tmdb_id: Math.abs(feedback.movieId),
    p_active: feedback.hidden,
    p_at: new Date().toISOString(),
    p_title: feedback.title,
    p_poster: feedback.posterPath,
  });
  if (error) throw new Error(error.message || "Could not save feedback");
}

export async function loadHiddenTitleIds(
  supabase: SupabaseClient,
  userId: string,
): Promise<number[]> {
  try {
    const { data, error } = await supabase
      .from("title_feedback")
      .select("media_type, tmdb_id")
      .eq("user_id", userId)
      .eq("active", true)
      // Через две недели отклонённое может попасться снова (как в iOS и в функции recommend).
      .gt("updated_at", new Date(Date.now() - HIDDEN_DAYS * 86_400_000).toISOString())
      .limit(1000);
    if (error || !data) return [];
    return data.map((row) =>
      appMediaId(row.media_type === "tv" ? "tv" : "movie", row.tmdb_id as number),
    );
  } catch {
    return [];
  }
}
