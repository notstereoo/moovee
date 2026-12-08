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

export async function getCollection(
  supabase: SupabaseClient,
  id: string,
): Promise<Collection | null> {
  const { data, error } = await supabase.from("collections").select("*").eq("id", id).maybeSingle();
  if (error) throw error;
  return data as Collection | null;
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
  return (data ?? []) as CollectionItem[];
}

export async function upsertMedia(supabase: SupabaseClient, movie: Movie) {
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const { error } = await supabase.from("media").upsert(
    {
      media_type: mediaType,
      tmdb_id: tmdbId,
      title: movie.title,
      year: yearOf(movie),
      poster_path: movie.posterPath,
      backdrop_path: movie.backdropPath,
      runtime: movie.runtime,
      genres: movie.genres?.map((g) => g.name).join("|") ?? "",
    },
    { onConflict: "media_type,tmdb_id", ignoreDuplicates: true },
  );
  if (error) throw error;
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
