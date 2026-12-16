import type { SupabaseClient } from "@supabase/supabase-js";
import { mediaParts, yearOf } from "./media";
import type { Movie } from "./types";
import { upsertMedia } from "./collections";

export type FavoriteRow = {
  tmdb_id: number;
  media_type: "movie" | "tv";
  position: number;
  media?: { title: string; year: string | null; poster_path: string | null } | null;
};

async function listFav(
  supabase: SupabaseClient,
  table: "favorite_movies" | "favorite_series",
  userId: string,
): Promise<FavoriteRow[]> {
  const { data, error } = await supabase
    .from(table)
    .select("tmdb_id, media_type, position, media(title, year, poster_path)")
    .eq("user_id", userId)
    .order("position", { ascending: true });
  if (error) throw error;
  return (data ?? []).map((row) => {
    const mediaRaw = row.media as
      | { title: string; year: string | null; poster_path: string | null }
      | { title: string; year: string | null; poster_path: string | null }[]
      | null;
    const media = Array.isArray(mediaRaw) ? mediaRaw[0] ?? null : mediaRaw;
    return {
      tmdb_id: row.tmdb_id as number,
      media_type: row.media_type as "movie" | "tv",
      position: row.position as number,
      media,
    };
  });
}

export async function listFavoriteMovies(supabase: SupabaseClient, userId: string) {
  return listFav(supabase, "favorite_movies", userId);
}

export async function listFavoriteSeries(supabase: SupabaseClient, userId: string) {
  return listFav(supabase, "favorite_series", userId);
}

export async function listAllFavoriteTitles(supabase: SupabaseClient, userId: string) {
  const [movies, series] = await Promise.all([
    listFavoriteMovies(supabase, userId),
    listFavoriteSeries(supabase, userId),
  ]);
  return [...movies, ...series].sort((a, b) => a.position - b.position);
}

/** Переставить избранные тайтлы: position = индекс в новом порядке. */
export async function reorderFavoriteTitles(
  supabase: SupabaseClient,
  userId: string,
  ordered: { mediaType: "movie" | "tv"; tmdbId: number }[],
): Promise<void> {
  await Promise.all(
    ordered.map(async (item, position) => {
      const table = item.mediaType === "tv" ? "favorite_series" : "favorite_movies";
      const { error } = await supabase
        .from(table)
        .update({ position })
        .eq("user_id", userId)
        .eq("tmdb_id", item.tmdbId);
      if (error) throw error;
    }),
  );
}

export async function isFavorite(
  supabase: SupabaseClient,
  userId: string,
  movieId: number,
): Promise<boolean> {
  const { mediaType, tmdbId } = mediaParts(movieId);
  const table = mediaType === "tv" ? "favorite_series" : "favorite_movies";
  const { data } = await supabase
    .from(table)
    .select("tmdb_id")
    .eq("user_id", userId)
    .eq("tmdb_id", tmdbId)
    .maybeSingle();
  return Boolean(data);
}

export async function toggleFavorite(
  supabase: SupabaseClient,
  userId: string,
  movie: Movie,
): Promise<boolean> {
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const table = mediaType === "tv" ? "favorite_series" : "favorite_movies";
  const existing = await isFavorite(supabase, userId, movie.id);
  if (existing) {
    const { error } = await supabase
      .from(table)
      .delete()
      .eq("user_id", userId)
      .eq("tmdb_id", tmdbId);
    if (error) throw error;
    return false;
  }
  await upsertMedia(supabase, movie);
  const { data: rows } = await supabase.from(table).select("position").eq("user_id", userId);
  const nextPos =
    rows && rows.length > 0 ? Math.max(...rows.map((r) => r.position as number)) + 1 : 0;
  const { error } = await supabase.from(table).insert({
    user_id: userId,
    media_type: mediaType,
    tmdb_id: tmdbId,
    position: nextPos,
  });
  if (error) throw error;
  return true;
}

export async function listFavoritePeople(
  supabase: SupabaseClient,
  userId: string,
  kind: "actors" | "directors",
) {
  const table = kind === "actors" ? "favorite_actors" : "favorite_directors";
  const { data, error } = await supabase
    .from(table)
    .select("person_id, position, people(person_id, name, profile_path, known_for_department)")
    .eq("user_id", userId)
    .order("position", { ascending: true });
  if (error) throw error;
  return (data ?? []).map((r) => ({
    personId: r.person_id as number,
    position: r.position as number,
    name: (r.people as { name?: string } | null)?.name ?? "Unknown",
    profilePath: (r.people as { profile_path?: string | null } | null)?.profile_path ?? null,
    department:
      (r.people as { known_for_department?: string | null } | null)?.known_for_department ?? null,
  }));
}

/** Подписки на людей (person_follows) — как iOS FollowList actors/directors. */
export async function listFollowedPeople(supabase: SupabaseClient, userId: string) {
  const { data, error } = await supabase
    .from("person_follows")
    .select("person_id, people(person_id, name, profile_path, known_for_department)")
    .eq("user_id", userId)
    .order("created_at", { ascending: false });
  if (error) throw error;
  return (data ?? []).map((r) => {
    const peopleRaw = r.people as
      | {
          name?: string;
          profile_path?: string | null;
          known_for_department?: string | null;
        }
      | {
          name?: string;
          profile_path?: string | null;
          known_for_department?: string | null;
        }[]
      | null;
    const people = Array.isArray(peopleRaw) ? peopleRaw[0] ?? null : peopleRaw;
    return {
      personId: r.person_id as number,
      name: people?.name ?? "Unknown",
      profilePath: people?.profile_path ?? null,
      department: people?.known_for_department ?? null,
    };
  });
}

export async function upsertPerson(
  supabase: SupabaseClient,
  person: {
    id: number;
    name: string;
    profilePath?: string | null;
    knownForDepartment?: string | null;
  },
) {
  const { error } = await supabase.from("people").upsert(
    {
      person_id: person.id,
      name: person.name,
      profile_path: person.profilePath ?? null,
      known_for_department: person.knownForDepartment ?? null,
    },
    { onConflict: "person_id" },
  );
  if (error) throw error;
}

export async function toggleFavoritePerson(
  supabase: SupabaseClient,
  userId: string,
  person: {
    id: number;
    name: string;
    profilePath?: string | null;
    knownForDepartment?: string | null;
  },
  asDirector: boolean,
): Promise<boolean> {
  const table = asDirector ? "favorite_directors" : "favorite_actors";
  const { data: existing } = await supabase
    .from(table)
    .select("person_id")
    .eq("user_id", userId)
    .eq("person_id", person.id)
    .maybeSingle();
  if (existing) {
    const { error } = await supabase
      .from(table)
      .delete()
      .eq("user_id", userId)
      .eq("person_id", person.id);
    if (error) throw error;
    return false;
  }
  await upsertPerson(supabase, person);
  const { data: rows } = await supabase.from(table).select("position").eq("user_id", userId);
  const nextPos =
    rows && rows.length > 0 ? Math.max(...rows.map((r) => r.position as number)) + 1 : 0;
  const { error } = await supabase.from(table).insert({
    user_id: userId,
    person_id: person.id,
    position: nextPos,
  });
  if (error) throw error;
  return true;
}

export async function isInWatched(
  supabase: SupabaseClient,
  userId: string,
  movieId: number,
): Promise<boolean> {
  const { data: col } = await supabase
    .from("collections")
    .select("id")
    .eq("owner_id", userId)
    .eq("is_watched", true)
    .maybeSingle();
  if (!col) return false;
  const { mediaType, tmdbId } = mediaParts(movieId);
  const { data } = await supabase
    .from("collection_items")
    .select("id")
    .eq("collection_id", col.id)
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId)
    .maybeSingle();
  return Boolean(data);
}

export async function toggleWatched(
  supabase: SupabaseClient,
  userId: string,
  movie: Movie,
): Promise<boolean> {
  const { ensureSystemCollections, addMovieToCollection } = await import("./collections");
  await ensureSystemCollections(supabase, userId);
  const { data: col } = await supabase
    .from("collections")
    .select("id")
    .eq("owner_id", userId)
    .eq("is_watched", true)
    .maybeSingle();
  if (!col) throw new Error("Watched list missing");
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const { data: existing } = await supabase
    .from("collection_items")
    .select("id")
    .eq("collection_id", col.id)
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId)
    .maybeSingle();
  if (existing) {
    const { error } = await supabase.from("collection_items").delete().eq("id", existing.id);
    if (error) throw error;
    return false;
  }
  await addMovieToCollection(supabase, col.id, movie);
  void yearOf;
  return true;
}
