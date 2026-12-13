import type { SupabaseClient } from "@supabase/supabase-js";

export type EngagementTarget = "review" | "collection";

export type EngagementSummary = {
  likes: number;
  isLiked: boolean;
  comments: number;
};

export type EngagementComment = {
  id: string;
  authorId: string;
  authorUsername: string;
  authorName: string;
  body: string;
  createdAt: string;
};

const COMMENT_MAX = 500;

function names(target: EngagementTarget) {
  if (target === "review") {
    return { likes: "review_likes", comments: "review_comments", column: "review_id" };
  }
  return {
    likes: "collection_likes",
    comments: "collection_comments",
    column: "collection_id",
  };
}

function cleanComment(text: string): string {
  const body = text.trim();
  if (body.length < 1 || body.length > COMMENT_MAX) {
    throw new Error("Comment must be 1–500 characters");
  }
  return body;
}

type ProfileEmbed = { username?: string | null; display_name?: string | null };

function oneProfile(raw: ProfileEmbed | ProfileEmbed[] | null | undefined): ProfileEmbed | null {
  if (!raw) return null;
  return Array.isArray(raw) ? (raw[0] ?? null) : raw;
}

export async function summary(
  supabase: SupabaseClient,
  target: EngagementTarget,
  id: string,
): Promise<EngagementSummary> {
  const n = names(target);
  const {
    data: { session },
  } = await supabase.auth.getSession();
  const me = session?.user?.id ?? null;

  const [likesRes, commentsRes, mineRes] = await Promise.all([
    supabase.from(n.likes).select("*", { count: "exact", head: true }).eq(n.column, id),
    supabase.from(n.comments).select("*", { count: "exact", head: true }).eq(n.column, id),
    me
      ? supabase
          .from(n.likes)
          .select("user_id")
          .eq(n.column, id)
          .eq("user_id", me)
          .maybeSingle()
      : Promise.resolve({ data: null, error: null }),
  ]);
  if (likesRes.error) throw likesRes.error;
  if (commentsRes.error) throw commentsRes.error;
  if (mineRes.error) throw mineRes.error;

  return {
    likes: likesRes.count ?? 0,
    isLiked: Boolean(mineRes.data),
    comments: commentsRes.count ?? 0,
  };
}

export async function setLiked(
  supabase: SupabaseClient,
  target: EngagementTarget,
  id: string,
  userId: string,
  liked: boolean,
) {
  const n = names(target);
  if (liked) {
    const { error } =
      target === "review"
        ? await supabase
            .from("review_likes")
            .upsert(
              { user_id: userId, review_id: id },
              { onConflict: "user_id,review_id", ignoreDuplicates: true },
            )
        : await supabase
            .from("collection_likes")
            .upsert(
              { user_id: userId, collection_id: id },
              { onConflict: "user_id,collection_id", ignoreDuplicates: true },
            );
    if (error) throw error;
    return;
  }
  const { error } = await supabase
    .from(n.likes)
    .delete()
    .eq("user_id", userId)
    .eq(n.column, id);
  if (error) throw error;
}

export async function listComments(
  supabase: SupabaseClient,
  target: EngagementTarget,
  id: string,
): Promise<EngagementComment[]> {
  const n = names(target);
  const { data, error } = await supabase
    .from(n.comments)
    .select("id, author_id, body, created_at, profiles(username, display_name)")
    .eq(n.column, id)
    .order("created_at", { ascending: true })
    .limit(500);
  if (error) throw error;

  return (data ?? []).map((row) => {
    const profile = oneProfile(row.profiles as ProfileEmbed | ProfileEmbed[] | null);
    const username = profile?.username?.trim() || "user";
    const display = profile?.display_name?.trim() || "";
    return {
      id: row.id as string,
      authorId: row.author_id as string,
      authorUsername: username,
      authorName: display || username,
      body: row.body as string,
      createdAt: row.created_at as string,
    };
  });
}

export async function addComment(
  supabase: SupabaseClient,
  target: EngagementTarget,
  id: string,
  userId: string,
  text: string,
) {
  const body = cleanComment(text);
  const { error } =
    target === "review"
      ? await supabase.from("review_comments").insert({ author_id: userId, review_id: id, body })
      : await supabase
          .from("collection_comments")
          .insert({ author_id: userId, collection_id: id, body });
  if (error) throw error;
}

export async function deleteComment(
  supabase: SupabaseClient,
  target: EngagementTarget,
  commentId: string,
) {
  const n = names(target);
  const { error } = await supabase.from(n.comments).delete().eq("id", commentId);
  if (error) throw error;
}

async function countOwnedLikes(
  supabase: SupabaseClient,
  likesTable: "collection_likes" | "review_likes",
  fk: "collection_id" | "review_id",
  parent: "collections" | "reviews",
  ownerColumn: "owner_id" | "author_id",
  userId: string,
): Promise<number> {
  const { count, error } = await supabase
    .from(likesTable)
    .select(`${fk}, ${parent}!inner(${ownerColumn})`, { count: "exact", head: true })
    .eq(`${parent}.${ownerColumn}`, userId);
  if (!error) return count ?? 0;

  const { data, error: listError } = await supabase
    .from(parent)
    .select("id")
    .eq(ownerColumn, userId);
  if (listError || !data?.length) return 0;
  const ids = data.map((row) => row.id as string);
  const { count: fallback } = await supabase
    .from(likesTable)
    .select("*", { count: "exact", head: true })
    .in(fk, ids);
  return fallback ?? 0;
}

/** Лайки подборок и отзывов автора — счётчик на профиле. */
export async function totalLikesForUser(
  supabase: SupabaseClient,
  userId: string,
): Promise<number> {
  const [collections, reviews] = await Promise.all([
    countOwnedLikes(supabase, "collection_likes", "collection_id", "collections", "owner_id", userId),
    countOwnedLikes(supabase, "review_likes", "review_id", "reviews", "author_id", userId),
  ]);
  return collections + reviews;
}
