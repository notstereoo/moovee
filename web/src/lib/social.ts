import type { SupabaseClient } from "@supabase/supabase-js";
import type { Collection, Profile } from "./types";

export async function followUser(
  supabase: SupabaseClient,
  followerId: string,
  followeeId: string,
) {
  if (followerId === followeeId) return;
  const { error } = await supabase
    .from("follows")
    .upsert(
      { follower_id: followerId, followee_id: followeeId },
      { onConflict: "follower_id,followee_id", ignoreDuplicates: true },
    );
  if (error) throw error;
}

export async function unfollowUser(
  supabase: SupabaseClient,
  followerId: string,
  followeeId: string,
) {
  const { error } = await supabase
    .from("follows")
    .delete()
    .eq("follower_id", followerId)
    .eq("followee_id", followeeId);
  if (error) throw error;
}

export async function isFollowing(
  supabase: SupabaseClient,
  followerId: string,
  followeeId: string,
): Promise<boolean> {
  const { data } = await supabase
    .from("follows")
    .select("follower_id")
    .eq("follower_id", followerId)
    .eq("followee_id", followeeId)
    .maybeSingle();
  return Boolean(data);
}

export async function areFriends(
  supabase: SupabaseClient,
  a: string,
  b: string,
): Promise<boolean> {
  const [ab, ba] = await Promise.all([isFollowing(supabase, a, b), isFollowing(supabase, b, a)]);
  return ab && ba;
}

export async function listFollowers(
  supabase: SupabaseClient,
  userId: string,
): Promise<Profile[]> {
  const { data, error } = await supabase
    .from("follows")
    .select("follower_id, profiles!follows_follower_id_fkey(*)")
    .eq("followee_id", userId);
  if (error) throw error;
  return (data ?? [])
    .map((r) => {
      const raw = r.profiles as Profile | Profile[] | null;
      return Array.isArray(raw) ? raw[0] ?? null : raw;
    })
    .filter((p): p is Profile => p != null);
}

export async function listFollowing(
  supabase: SupabaseClient,
  userId: string,
): Promise<Profile[]> {
  const { data, error } = await supabase
    .from("follows")
    .select("followee_id, profiles!follows_followee_id_fkey(*)")
    .eq("follower_id", userId);
  if (error) throw error;
  return (data ?? [])
    .map((r) => {
      const raw = r.profiles as Profile | Profile[] | null;
      return Array.isArray(raw) ? raw[0] ?? null : raw;
    })
    .filter((p): p is Profile => p != null);
}

export async function followCounts(supabase: SupabaseClient, userId: string) {
  const [{ count: followers }, { count: following }] = await Promise.all([
    supabase
      .from("follows")
      .select("*", { count: "exact", head: true })
      .eq("followee_id", userId),
    supabase
      .from("follows")
      .select("*", { count: "exact", head: true })
      .eq("follower_id", userId),
  ]);
  return { followers: followers ?? 0, following: following ?? 0 };
}

export async function saveCollection(
  supabase: SupabaseClient,
  userId: string,
  collectionId: string,
) {
  const { error } = await supabase
    .from("saved_collections")
    .upsert(
      { user_id: userId, collection_id: collectionId },
      { onConflict: "user_id,collection_id", ignoreDuplicates: true },
    );
  if (error) throw error;
}

export async function unsaveCollection(
  supabase: SupabaseClient,
  userId: string,
  collectionId: string,
) {
  const { error } = await supabase
    .from("saved_collections")
    .delete()
    .eq("user_id", userId)
    .eq("collection_id", collectionId);
  if (error) throw error;
}

export async function isCollectionSaved(
  supabase: SupabaseClient,
  userId: string,
  collectionId: string,
): Promise<boolean> {
  const { data } = await supabase
    .from("saved_collections")
    .select("collection_id")
    .eq("user_id", userId)
    .eq("collection_id", collectionId)
    .maybeSingle();
  return Boolean(data);
}

export async function listSavedCollections(
  supabase: SupabaseClient,
  userId: string,
): Promise<Collection[]> {
  const { data, error } = await supabase
    .from("saved_collections")
    .select("collection_id, collections(*)")
    .eq("user_id", userId)
    .order("saved_at", { ascending: false });
  if (error) throw error;
  return (data ?? [])
    .map((r) => {
      const raw = r.collections as Collection | Collection[] | null;
      return Array.isArray(raw) ? raw[0] ?? null : raw;
    })
    .filter((c): c is Collection => c != null);
}

export async function listCommunityCollections(
  supabase: SupabaseClient,
  viewerId: string,
  limit = 40,
): Promise<Collection[]> {
  const { data, error } = await supabase
    .from("collections")
    .select("*")
    .eq("is_public", true)
    .eq("is_watch_later", false)
    .eq("is_watched", false)
    .neq("owner_id", viewerId)
    .order("created_at", { ascending: false })
    .limit(limit);
  if (error) throw error;
  return (data ?? []) as Collection[];
}

export async function collectionSaveCount(
  supabase: SupabaseClient,
  collectionId: string,
): Promise<number> {
  const { count } = await supabase
    .from("saved_collections")
    .select("*", { count: "exact", head: true })
    .eq("collection_id", collectionId);
  return count ?? 0;
}

export async function profileSavesCount(
  supabase: SupabaseClient,
  userId: string,
): Promise<number> {
  const { data: owned } = await supabase.from("collections").select("id").eq("owner_id", userId);
  const ids = (owned ?? []).map((c) => c.id);
  if (ids.length === 0) return 0;
  const { count } = await supabase
    .from("saved_collections")
    .select("*", { count: "exact", head: true })
    .in("collection_id", ids);
  return count ?? 0;
}

function usernameTerm(raw: string): string | null {
  const q = raw.trim().replace(/^@+/, "").replace(/[%_\\,()*"]/g, "").trim();
  return q ? `%${q}%` : null;
}

/** Пользователи по нику (`@query` и вкладка Users). */
export async function searchProfiles(
  supabase: SupabaseClient,
  query: string,
  limit = 20,
): Promise<Profile[]> {
  const pattern = usernameTerm(query);
  if (!pattern) return [];
  const { data, error } = await supabase
    .from("profiles")
    .select("*")
    .ilike("username", pattern)
    .order("username")
    .limit(limit);
  if (error) throw error;
  return (data ?? []) as Profile[];
}

export async function discoverProfiles(
  supabase: SupabaseClient,
  viewerId: string,
  limit = 8,
): Promise<Profile[]> {
  const following = await listFollowing(supabase, viewerId);
  const skip = new Set([viewerId, ...following.map((p) => p.id)]);
  const { data } = await supabase
    .from("profiles")
    .select("*")
    .eq("is_private", false)
    .order("username")
    .limit(limit * 3);
  return ((data ?? []) as Profile[]).filter((p) => !skip.has(p.id)).slice(0, limit);
}
