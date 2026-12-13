import type { SupabaseClient } from "@supabase/supabase-js";
import { mediaParts, yearOf } from "./media";
import type { Collection, CollectionItem, Movie } from "./types";

export async function ensureSystemCollections(
  supabase: SupabaseClient,
  userId: string,
): Promise<void> {
  const { data } = await supabase
    .from("collections")
    .select("id, is_watch_later, is_watched")
    .eq("owner_id", userId);

  const rows = data ?? [];
  if (!rows.some((c) => c.is_watch_later)) {
    await supabase.from("collections").insert({
      id: crypto.randomUUID(),
      owner_id: userId,
      title: "Watch later",
      details: "",
      is_public: false,
      is_watch_later: true,
      is_watched: false,
    });
  }
  if (!rows.some((c) => c.is_watched)) {
    await supabase.from("collections").insert({
      id: crypto.randomUUID(),
      owner_id: userId,
      title: "Watched",
      details: "",
      is_public: false,
      is_watch_later: false,
      is_watched: true,
    });
  }
}

export async function listMyCollections(
  supabase: SupabaseClient,
  userId: string,
): Promise<Collection[]> {
  const { data, error } = await supabase
    .from("collections")
    .select("*")
    .eq("owner_id", userId)
    .order("created_at", { ascending: false });
  if (error) throw error;
  return (data ?? []) as Collection[];
}

export type CollectionCardStats = {
  count: number;
  saves: number;
  posters: (string | null)[];
};

/** Постеры + число фильмов/сейвов для карточек коллекций. */
export async function collectionCardStats(
  supabase: SupabaseClient,
  collections: Collection[],
): Promise<Record<string, CollectionCardStats>> {
  const out: Record<string, CollectionCardStats> = {};
  await Promise.all(
    collections.map(async (c) => {
      const [items, savesRes] = await Promise.all([
        getCollectionItems(supabase, c.id).catch(() => []),
        supabase
          .from("saved_collections")
          .select("*", { count: "exact", head: true })
          .eq("collection_id", c.id),
      ]);
      const posters = [
        c.cover_poster_path,
        ...items.map((i) => i.media?.poster_path ?? null),
      ]
        .filter((p): p is string => Boolean(p))
        .filter((p, i, arr) => arr.indexOf(p) === i)
        .slice(0, 5);
      out[c.id] = {
        count: items.length,
        saves: savesRes.count ?? 0,
        posters: posters.length > 0 ? posters : [c.cover_poster_path],
      };
    }),
  );
  return out;
}

function ilikeTerm(raw: string): string | null {
  const q = raw.trim().replace(/^[@#]+/, "").replace(/[%_\\,()*"]/g, "").trim();
  return q ? `%${q}%` : null;
}

/** Открытые подборки по названию. Системные (watch later / watched) не входят. */
export async function searchPublicCollections(
  supabase: SupabaseClient,
  query: string,
  limit = 24,
): Promise<Collection[]> {
  const pattern = ilikeTerm(query);
  if (!pattern) return [];
  const { data, error } = await supabase
    .from("collections")
    .select("*")
    .eq("is_public", true)
    .eq("is_watch_later", false)
    .eq("is_watched", false)
    .ilike("title", pattern)
    .order("created_at", { ascending: false })
    .limit(limit);
  if (error) throw error;
  return (data ?? []) as Collection[];
}

export async function getCollection(
  supabase: SupabaseClient,
  id: string,
): Promise<Collection | null> {
  const { data, error } = await supabase.from("collections").select("*").eq("id", id).maybeSingle();
  if (error) throw error;
  return data as Collection | null;
}

type MediaEmbed = {
  title: string;
  year: string | null;
  poster_path: string | null;
};

function normalizeMediaEmbed(
  raw: MediaEmbed | MediaEmbed[] | null | undefined,
): MediaEmbed | null {
  if (!raw) return null;
  return Array.isArray(raw) ? (raw[0] ?? null) : raw;
}

export async function getCollectionItems(
  supabase: SupabaseClient,
  collectionId: string,
): Promise<CollectionItem[]> {
  const { data, error } = await supabase
    .from("collection_items")
    .select("*, media(title, year, poster_path)")
    .eq("collection_id", collectionId)
    .order("position", { ascending: true });
  if (error) throw error;
  return (data ?? []).map((row) => ({
    ...(row as CollectionItem),
    media: normalizeMediaEmbed(
      row.media as MediaEmbed | MediaEmbed[] | null | undefined,
    ),
  }));
}

export async function upsertMedia(supabase: SupabaseClient, movie: Movie) {
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const row = {
    media_type: mediaType,
    tmdb_id: tmdbId,
    title: movie.title,
    year: yearOf(movie),
    poster_path: movie.posterPath,
    backdrop_path: movie.backdropPath,
    runtime: movie.runtime,
    genres: movie.genres?.map((g) => g.name).join("|") ?? "",
    updated_at: new Date().toISOString(),
  };

  // insert-or-ignore: раньше UPDATE по media был запрещён RLS.
  const { error: insertError } = await supabase
    .from("media")
    .upsert(row, { onConflict: "media_type,tmdb_id", ignoreDuplicates: true });
  if (insertError) throw insertError;

  // Добиваем пустой постер / метаданные, если политика update уже есть.
  if (movie.posterPath) {
    await supabase
      .from("media")
      .update({
        poster_path: movie.posterPath,
        backdrop_path: movie.backdropPath,
        title: movie.title,
        year: yearOf(movie),
        runtime: movie.runtime,
        genres: row.genres,
        updated_at: row.updated_at,
      })
      .eq("media_type", mediaType)
      .eq("tmdb_id", tmdbId)
      .is("poster_path", null);
  }
}

export async function addMovieToCollection(
  supabase: SupabaseClient,
  collectionId: string,
  movie: Movie,
) {
  await upsertMedia(supabase, movie);
  const { mediaType, tmdbId } = mediaParts(movie.id);

  const { data: existing } = await supabase
    .from("collection_items")
    .select("id")
    .eq("collection_id", collectionId)
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId)
    .maybeSingle();
  if (existing) return;

  const { count } = await supabase
    .from("collection_items")
    .select("*", { count: "exact", head: true })
    .eq("collection_id", collectionId);

  const { error } = await supabase.from("collection_items").insert({
    id: crypto.randomUUID(),
    collection_id: collectionId,
    media_type: mediaType,
    tmdb_id: tmdbId,
    position: count ?? 0,
  });
  if (error) throw error;

  // Обложка коллекции — первый постер, если ещё пусто.
  if (movie.posterPath) {
    await supabase
      .from("collections")
      .update({ cover_poster_path: movie.posterPath })
      .eq("id", collectionId)
      .is("cover_poster_path", null);
  }
}

export async function removeMovieFromCollection(
  supabase: SupabaseClient,
  collectionId: string,
  movie: Movie,
) {
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const { error } = await supabase
    .from("collection_items")
    .delete()
    .eq("collection_id", collectionId)
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId);
  if (error) throw error;
}

export async function collectionIdsContainingMovie(
  supabase: SupabaseClient,
  userId: string,
  movie: Movie,
): Promise<Set<string>> {
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const { data: mine } = await supabase
    .from("collections")
    .select("id")
    .eq("owner_id", userId);
  const ids = (mine ?? []).map((c) => c.id as string);
  if (ids.length === 0) return new Set();

  const { data, error } = await supabase
    .from("collection_items")
    .select("collection_id")
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId)
    .in("collection_id", ids);
  if (error) throw error;
  return new Set((data ?? []).map((r) => r.collection_id as string));
}

export async function createCollection(
  supabase: SupabaseClient,
  userId: string,
  input: { title: string; details?: string; isPublic?: boolean },
): Promise<Collection> {
  const row = {
    id: crypto.randomUUID(),
    owner_id: userId,
    title: input.title.trim(),
    details: input.details?.trim() ?? "",
    is_public: input.isPublic ?? true,
    is_watch_later: false,
    is_watched: false,
  };
  const { data, error } = await supabase.from("collections").insert(row).select().single();
  if (error) throw error;
  return data as Collection;
}
