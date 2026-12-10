import type { SupabaseClient } from "@supabase/supabase-js";
import { mediaParts } from "./media";
import { upsertMedia } from "./collections";
import type { Movie, Rating, Review } from "./types";

export async function communityRating(
  supabase: SupabaseClient,
  movieId: number,
): Promise<{ average: number | null; votes: number }> {
  const { mediaType, tmdbId } = mediaParts(movieId);
  const { data, error } = await supabase.rpc("community_rating", {
    p_type: mediaType,
    p_id: tmdbId,
  });
  if (error) throw error;
  const row = Array.isArray(data) ? data[0] : data;
  return {
    average: row?.average ?? null,
    votes: Number(row?.votes ?? 0),
  };
}

export async function myRating(
  supabase: SupabaseClient,
  userId: string,
  movieId: number,
): Promise<Rating | null> {
  const { mediaType, tmdbId } = mediaParts(movieId);
  const { data, error } = await supabase
    .from("ratings")
    .select("*")
    .eq("user_id", userId)
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId)
    .maybeSingle();
  if (error) throw error;
  return data as Rating | null;
}

export async function setRating(
  supabase: SupabaseClient,
  userId: string,
  movie: Movie,
  rating: number,
) {
  await upsertMedia(supabase, movie);
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const { error } = await supabase.from("ratings").upsert({
    user_id: userId,
    media_type: mediaType,
    tmdb_id: tmdbId,
    rating,
  });
  if (error) throw error;
}

export async function listReviews(
  supabase: SupabaseClient,
  movieId: number,
): Promise<Review[]> {
  const { mediaType, tmdbId } = mediaParts(movieId);
  const { data, error } = await supabase
    .from("reviews")
    .select("*, profiles(username, display_name, avatar_path)")
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId)
    .order("created_at", { ascending: false })
    .limit(40);
  if (error) throw error;
  return (data ?? []) as Review[];
}

export async function upsertReview(
  supabase: SupabaseClient,
  userId: string,
  movie: Movie,
  body: string,
  hasSpoilers: boolean,
): Promise<Review> {
  await upsertMedia(supabase, movie);
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const text = body.trim();
  if (text.length < 1 || text.length > 1000) throw new Error("Review must be 1–1000 characters");

  const { data: existing } = await supabase
    .from("reviews")
    .select("*")
    .eq("author_id", userId)
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId)
    .maybeSingle();

  if (existing) {
    const { data, error } = await supabase
      .from("reviews")
      .update({ body: text, has_spoilers: hasSpoilers })
      .eq("id", existing.id)
      .select("*")
      .single();
    if (error) throw error;
    return data as Review;
  }

  const id = crypto.randomUUID();
  const { data, error } = await supabase
    .from("reviews")
    .insert({
      id,
      author_id: userId,
      media_type: mediaType,
      tmdb_id: tmdbId,
      body: text,
      has_spoilers: hasSpoilers,
    })
    .select("*")
    .single();
  if (error) throw error;
  return data as Review;
}
