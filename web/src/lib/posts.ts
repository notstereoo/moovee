import type { SupabaseClient } from "@supabase/supabase-js";
import type {
  Collection,
  CollectionItem,
  CollectionSnapshot,
  FeedPost,
  PostComment,
  Review,
  ReviewSnapshot,
} from "./types";

const FEED_LIMIT = 20;

type PostRow = {
  id: string;
  author_id: string;
  kind: "collection" | "review";
  caption: string;
  payload: {
    collection?: CollectionSnapshot | null;
    review?: ReviewSnapshot | null;
  };
  created_at: string;
  profiles?: { username: string; display_name: string } | null;
};

function mapPost(
  row: PostRow,
  likeCount: number,
  isLiked: boolean,
  commentCount: number,
): FeedPost | null {
  if (!row.payload?.collection && !row.payload?.review) return null;
  const username = row.profiles?.username ?? "user";
  const name = row.profiles?.display_name?.trim() || username;
  return {
    id: row.id,
    author_id: row.author_id,
    authorUsername: username,
    authorName: name,
    kind: row.kind,
    caption: row.caption ?? "",
    created_at: row.created_at,
    collection: row.payload.collection ?? null,
    review: row.payload.review ?? null,
    likeCount,
    isLiked,
    commentCount,
  };
}

/** Лёгкий decorate: только «мои» лайки. Без выгрузки всех likes/comments. */
async function decorateLight(
  supabase: SupabaseClient,
  rows: PostRow[],
  viewerId: string,
): Promise<FeedPost[]> {
  if (rows.length === 0) return [];
  const ids = rows.map((r) => r.id);
  const { data: myLikes } = await supabase
    .from("post_likes")
    .select("post_id")
    .eq("user_id", viewerId)
    .in("post_id", ids);
  const mine = new Set((myLikes ?? []).map((r) => r.post_id as string));
  return rows
    .map((row) => mapPost(row, 0, mine.has(row.id), 0))
    .filter((p): p is FeedPost => p != null);
}

export async function listFollowingIds(
  supabase: SupabaseClient,
  userId: string,
): Promise<string[]> {
  const { data } = await supabase.from("follows").select("followee_id").eq("follower_id", userId);
  return (data ?? []).map((r) => r.followee_id as string);
}

export async function feedFollowing(
  supabase: SupabaseClient,
  userId: string,
): Promise<FeedPost[]> {
  const following = await listFollowingIds(supabase, userId);
  const ids = [...new Set([...following, userId])];
  const { data, error } = await supabase
    .from("posts")
    .select("id, author_id, kind, caption, payload, created_at, profiles!author_id(username, display_name)")
    .in("author_id", ids)
    .order("created_at", { ascending: false })
    .limit(FEED_LIMIT);
  if (error) throw error;
  return decorateLight(supabase, normalizeRows(data), userId);
}

export async function feedDiscover(
  supabase: SupabaseClient,
  userId: string,
): Promise<FeedPost[]> {
  const following = await listFollowingIds(supabase, userId);
  let query = supabase
    .from("posts")
    .select("id, author_id, kind, caption, payload, created_at, profiles!author_id(username, display_name)")
    .neq("author_id", userId)
    .order("created_at", { ascending: false })
    .limit(FEED_LIMIT);

  // Если подписок мало — фильтруем на сервере через not.in
  if (following.length > 0 && following.length <= 50) {
    query = query.not("author_id", "in", `(${following.join(",")})`);
  }

  const { data, error } = await query;
  if (error) throw error;

  let rows = normalizeRows(data);
  if (following.length > 50) {
    const skip = new Set(following);
    rows = rows.filter((r) => !skip.has(r.author_id));
  }
  return decorateLight(supabase, rows, userId);
}

export async function postsByAuthor(
  supabase: SupabaseClient,
  authorId: string,
  viewerId: string,
): Promise<FeedPost[]> {
  const { data, error } = await supabase
    .from("posts")
    .select("id, author_id, kind, caption, payload, created_at, profiles!author_id(username, display_name)")
    .eq("author_id", authorId)
    .order("created_at", { ascending: false })
    .limit(FEED_LIMIT);
  if (error) throw error;
  return decorateLight(supabase, normalizeRows(data), viewerId);
}

function normalizeRows(data: unknown): PostRow[] {
  return ((data as Record<string, unknown>[] | null) ?? []).map((row) => {
    const raw = row.profiles as
      | { username: string; display_name: string }
      | { username: string; display_name: string }[]
      | null;
    const profiles = Array.isArray(raw) ? raw[0] ?? null : raw;
    return { ...(row as object), profiles } as PostRow;
  });
}

export async function setPostLiked(
  supabase: SupabaseClient,
  userId: string,
  postId: string,
  liked: boolean,
) {
  if (liked) {
    const { error } = await supabase
      .from("post_likes")
      .upsert({ user_id: userId, post_id: postId }, { onConflict: "user_id,post_id", ignoreDuplicates: true });
    if (error) throw error;
  } else {
    const { error } = await supabase
      .from("post_likes")
      .delete()
      .eq("user_id", userId)
      .eq("post_id", postId);
    if (error) throw error;
  }
}

export async function deletePost(supabase: SupabaseClient, userId: string, postId: string) {
  const { error } = await supabase
    .from("posts")
    .delete()
    .eq("id", postId)
    .eq("author_id", userId);
  if (error) throw error;
}

export async function listComments(
  supabase: SupabaseClient,
  postId: string,
): Promise<PostComment[]> {
  const { data, error } = await supabase
    .from("post_comments")
    .select("*, profiles!author_id(username, display_name)")
    .eq("post_id", postId)
    .order("created_at", { ascending: true })
    .limit(500);
  if (error) throw error;
  return (data ?? []).map((r) => {
    const username = r.profiles?.username ?? "user";
    const name = r.profiles?.display_name?.trim() || username;
    return {
      id: r.id,
      post_id: r.post_id,
      author_id: r.author_id,
      authorUsername: username,
      authorName: name,
      text: r.body,
      created_at: r.created_at,
    };
  });
}

export async function addComment(
  supabase: SupabaseClient,
  userId: string,
  postId: string,
  text: string,
) {
  const body = text.trim();
  if (!body) throw new Error("Write something first.");
  if (body.length > 500) throw new Error("The comment is too long.");
  const { error } = await supabase.from("post_comments").insert({
    post_id: postId,
    author_id: userId,
    body,
  });
  if (error) throw error;
}

export async function deleteComment(supabase: SupabaseClient, commentId: string) {
  const { error } = await supabase.from("post_comments").delete().eq("id", commentId);
  if (error) throw error;
}

export async function reportPost(
  supabase: SupabaseClient,
  userId: string,
  postId: string,
  reason: string,
) {
  const { error } = await supabase.from("reports").insert({
    reporter_id: userId,
    target_type: "post",
    target_id: postId,
    reason,
  });
  if (error) throw error;
}

function collectionSnapshot(
  collection: Collection,
  items: CollectionItem[],
): CollectionSnapshot {
  const posters = [
    collection.cover_poster_path,
    ...items.map((i) => i.media?.poster_path ?? null),
  ]
    .filter((p): p is string => Boolean(p))
    .filter((p, i, arr) => arr.indexOf(p) === i)
    .slice(0, 5);
  return {
    collectionID: collection.id,
    title: collection.title,
    details: collection.details ?? "",
    themeID: collection.theme_id ?? "",
    posterPaths: posters,
    filmCount: items.length,
  };
}

export async function publishCollection(
  supabase: SupabaseClient,
  userId: string,
  collection: Collection,
  items: CollectionItem[],
  caption = "",
) {
  if (!collection.is_public) throw new Error("Only public collections can be published.");
  const text = caption.trim();
  if (text.length > 280) throw new Error("The caption is too long.");
  const { error } = await supabase.from("posts").upsert(
    {
      author_id: userId,
      kind: "collection",
      ref_id: collection.id,
      caption: text,
      payload: { collection: collectionSnapshot(collection, items) },
    },
    { onConflict: "author_id,kind,ref_id" },
  );
  if (error) throw error;
}

export async function publishReview(
  supabase: SupabaseClient,
  userId: string,
  review: Review,
  snapshot: ReviewSnapshot,
  caption = "",
) {
  const text = caption.trim();
  if (text.length > 280) throw new Error("The caption is too long.");
  const { error } = await supabase.from("posts").upsert(
    {
      author_id: userId,
      kind: "review",
      ref_id: review.id,
      caption: text,
      payload: { review: snapshot },
    },
    { onConflict: "author_id,kind,ref_id" },
  );
  if (error) throw error;
}

export function ageText(iso: string): string {
  const then = new Date(iso).getTime();
  const now = Date.now();
  const sec = Math.max(0, Math.floor((now - then) / 1000));
  if (sec < 60) return "now";
  const min = Math.floor(sec / 60);
  if (min < 60) return `${min}m ago`;
  const hr = Math.floor(min / 60);
  if (hr < 24) return `${hr}h ago`;
  const day = Math.floor(hr / 24);
  if (day < 30) return `${day}d ago`;
  return new Date(iso).toLocaleDateString();
}
