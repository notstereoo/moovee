"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { CollectionCard } from "./CollectionCard";
import { CommentsSheet } from "./CommentsSheet";
import { toast } from "./Toast";
import { createClient } from "@/lib/supabase/client";
import { ageText, deletePost, reportPost, setPostLiked } from "@/lib/posts";
import { posterUrl } from "@/lib/media";
import type { FeedPost } from "@/lib/types";

export function FeedPostCard({
  post,
  viewerId,
}: {
  post: FeedPost;
  viewerId: string | null;
}) {
  const router = useRouter();
  const [liked, setLiked] = useState(post.isLiked);
  const [likes, setLikes] = useState(post.likeCount);
  const [commentsOpen, setCommentsOpen] = useState(false);
  const [pending, start] = useTransition();

  function toggleLike() {
    if (!viewerId) return;
    const next = !liked;
    setLiked(next);
    setLikes((n) => n + (next ? 1 : -1));
    start(async () => {
      try {
        const supabase = createClient();
        await setPostLiked(supabase, viewerId, post.id, next);
      } catch {
        setLiked(!next);
        setLikes((n) => n + (next ? -1 : 1));
        toast("Could not update like");
      }
    });
  }

  function onDelete() {
    if (!viewerId || viewerId !== post.author_id) return;
    start(async () => {
      try {
        const supabase = createClient();
        await deletePost(supabase, viewerId, post.id);
        toast("Post deleted");
        router.refresh();
      } catch {
        toast("Could not delete");
      }
    });
  }

  function onReport(reason: string) {
    if (!viewerId) return;
    start(async () => {
      try {
        const supabase = createClient();
        await reportPost(supabase, viewerId, post.id, reason);
        toast("Report sent");
      } catch {
        toast("Could not report");
      }
    });
  }

  const initial = (post.authorName || post.authorUsername || "?").slice(0, 1).toUpperCase();

  return (
    <article className="space-y-3 rounded-[var(--radius-post)] bg-[var(--bg-elevated)] p-4 md:border md:border-[var(--separator)] md:p-5 md:shadow-sm">
      <div className="flex items-center gap-3">
        <Link
          href={`/u/${post.authorUsername}`}
          className="grid h-10 w-10 place-items-center rounded-full bg-[var(--pink)]/20 text-sm font-bold text-[var(--pink)]"
        >
          {initial}
        </Link>
        <div className="min-w-0 flex-1">
          <Link href={`/u/${post.authorUsername}`} className="text-sm font-semibold">
            {post.authorName}
          </Link>
          <p className="text-xs text-[var(--secondary)]">
            @{post.authorUsername} · {ageText(post.created_at)}
            {post.kind === "review" && post.review
              ? ` · Rated ${post.review.rating} of 10`
              : post.kind === "collection"
                ? " · Collection"
                : null}
          </p>
        </div>
        {viewerId === post.author_id ? (
          <button
            type="button"
            className="text-xs font-semibold text-[var(--secondary)]"
            disabled={pending}
            onClick={onDelete}
          >
            Delete
          </button>
        ) : viewerId ? (
          <details className="relative">
            <summary className="cursor-pointer list-none text-xs font-semibold text-[var(--secondary)]">
              Report
            </summary>
            <div className="absolute right-0 z-10 mt-1 min-w-[160px] rounded-xl border border-[var(--separator)] bg-[var(--bg-elevated)] p-1 shadow-lg">
              {["spam", "abuse", "spoiler", "inappropriate", "other"].map((r) => (
                <button
                  key={r}
                  type="button"
                  className="block w-full rounded-lg px-3 py-2 text-left text-xs capitalize hover:bg-[var(--bg-secondary)]"
                  onClick={() => onReport(r)}
                >
                  {r}
                </button>
              ))}
            </div>
          </details>
        ) : null}
      </div>

      {post.caption ? (
        <p className="text-[15px] leading-relaxed">{post.caption}</p>
      ) : null}

      {post.kind === "review" && post.review ? (
        <ReviewBody review={post.review} />
      ) : null}

      {post.kind === "collection" && post.collection ? (
        <CollectionCard
          collection={{
            id: post.collection.collectionID,
            owner_id: post.author_id,
            title: post.collection.title,
            details: post.collection.details,
            is_public: true,
            cover_poster_path: post.collection.posterPaths[0] ?? null,
            theme_id: post.collection.themeID,
            pin_position: 0,
            is_watch_later: false,
            is_watched: false,
            created_at: post.created_at,
          }}
          count={post.collection.filmCount}
          posters={post.collection.posterPaths}
          saves={0}
        />
      ) : null}

      <div className="flex items-center gap-4 pt-1 text-sm font-semibold text-[var(--secondary)]">
        <button
          type="button"
          className={liked ? "text-[var(--pink)]" : undefined}
          disabled={!viewerId || pending}
          onClick={toggleLike}
        >
          {liked ? "♥" : "♡"} {likes}
        </button>
        <button type="button" onClick={() => setCommentsOpen(true)}>
          💬 {post.commentCount}
        </button>
      </div>

      {commentsOpen ? (
        <CommentsSheet
          postId={post.id}
          viewerId={viewerId}
          onClose={() => setCommentsOpen(false)}
        />
      ) : null}
    </article>
  );
}

function ReviewBody({
  review,
}: {
  review: NonNullable<FeedPost["review"]>;
}) {
  const poster = posterUrl(review.posterPath, "w500");
  return (
    <Link
      href={`/title/${review.movieID}`}
      className="relative block overflow-hidden rounded-[var(--radius-post)]"
      style={{ minHeight: 160 }}
    >
      {poster ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          src={poster}
          alt=""
          className="absolute inset-0 h-full w-full scale-150 object-cover opacity-40 blur-2xl"
        />
      ) : null}
      <div className="absolute inset-0 bg-[linear-gradient(160deg,#383838_0%,#0f0f10_100%)] opacity-90" />
      <div className="relative z-[1] flex gap-4 p-4 text-white">
        {poster ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img
            src={posterUrl(review.posterPath, "w185") ?? ""}
            alt=""
            className="h-[108px] w-[72px] rounded-[10px] object-cover shadow-lg"
          />
        ) : null}
        <div className="min-w-0 flex-1">
          <p
            className="font-bold leading-none tracking-tight"
            style={{ fontSize: 34, fontFamily: "ui-rounded, system-ui", color: "var(--yellow)" }}
          >
            {review.rating}
          </p>
          <p className="mt-2 truncate text-base font-semibold">{review.title}</p>
          {review.year ? <p className="text-xs text-white/60">{review.year}</p> : null}
          {review.text ? (
            <p className="mt-2 line-clamp-3 text-sm leading-relaxed text-white/85">{review.text}</p>
          ) : null}
        </div>
      </div>
    </Link>
  );
}
