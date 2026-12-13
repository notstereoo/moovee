"use client";

import { Heart, MessageCircle } from "lucide-react";
import { FormEvent, useEffect, useState } from "react";
import { DEMO_MODE } from "@/lib/demo";
import {
  addComment,
  deleteComment,
  listComments,
  setLiked,
  summary,
  type EngagementComment,
  type EngagementSummary,
  type EngagementTarget,
} from "@/lib/engagement";
import { createClient } from "@/lib/supabase/client";
import { toast } from "./Toast";

const emptySummary: EngagementSummary = { likes: 0, isLiked: false, comments: 0 };

function ageText(iso: string): string {
  const then = new Date(iso).getTime();
  if (!Number.isFinite(then)) return "";
  const sec = Math.max(0, (Date.now() - then) / 1000);
  if (sec < 60) return "now";
  if (sec < 3600) return `${Math.floor(sec / 60)}m`;
  if (sec < 86400) return `${Math.floor(sec / 3600)}h`;
  return `${Math.floor(sec / 86400)}d`;
}

export function EngagementBar({
  target,
  id,
  ownerId,
  compact = false,
}: {
  target: EngagementTarget;
  id: string;
  ownerId?: string | null;
  compact?: boolean;
}) {
  const [me, setMe] = useState<string | null>(null);
  const [stats, setStats] = useState<EngagementSummary>(emptySummary);
  const [open, setOpen] = useState(false);
  const [comments, setComments] = useState<EngagementComment[]>([]);
  const [loadingComments, setLoadingComments] = useState(false);
  const [draft, setDraft] = useState("");
  const [sending, setSending] = useState(false);

  useEffect(() => {
    if (DEMO_MODE) return;
    let cancelled = false;
    const supabase = createClient();
    void (async () => {
      const {
        data: { session },
      } = await supabase.auth.getSession();
      if (cancelled) return;
      setMe(session?.user?.id ?? null);
      try {
        const next = await summary(supabase, target, id);
        if (!cancelled) setStats(next);
      } catch {
        /* counters stay at zero */
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [target, id]);

  useEffect(() => {
    if (!open || DEMO_MODE) return;
    let cancelled = false;
    void listComments(createClient(), target, id)
      .then((rows) => {
        if (!cancelled) setComments(rows);
      })
      .catch(() => {
        if (!cancelled) toast("Could not load comments");
      })
      .finally(() => {
        if (!cancelled) setLoadingComments(false);
      });
    return () => {
      cancelled = true;
    };
  }, [open, target, id]);

  async function toggleLike() {
    if (DEMO_MODE) {
      toast("Preview only");
      return;
    }
    if (!me) {
      toast("Sign in to like");
      return;
    }
    const nextLiked = !stats.isLiked;
    const previous = stats;
    setStats({
      ...stats,
      isLiked: nextLiked,
      likes: Math.max(0, stats.likes + (nextLiked ? 1 : -1)),
    });
    try {
      await setLiked(createClient(), target, id, me, nextLiked);
    } catch (err) {
      setStats(previous);
      toast(err instanceof Error ? err.message : "Could not update like");
    }
  }

  async function onSend(e: FormEvent) {
    e.preventDefault();
    if (DEMO_MODE) {
      toast("Preview only");
      return;
    }
    if (!me) {
      toast("Sign in to comment");
      return;
    }
    setSending(true);
    try {
      await addComment(createClient(), target, id, me, draft);
      const rows = await listComments(createClient(), target, id);
      setComments(rows);
      setStats((current) => ({ ...current, comments: rows.length }));
      setDraft("");
    } catch (err) {
      toast(err instanceof Error ? err.message : "Could not comment");
    } finally {
      setSending(false);
    }
  }

  async function remove(comment: EngagementComment) {
    const previous = comments;
    setComments((rows) => rows.filter((row) => row.id !== comment.id));
    setStats((current) => ({ ...current, comments: Math.max(0, current.comments - 1) }));
    try {
      await deleteComment(createClient(), target, comment.id);
    } catch (err) {
      setComments(previous);
      setStats((current) => ({ ...current, comments: current.comments + 1 }));
      toast(err instanceof Error ? err.message : "Could not delete comment");
    }
  }

  return (
    <>
      <div className={compact ? "engage-bar is-compact" : "engage-bar"}>
        <button
          type="button"
          className={stats.isLiked ? "is-liked" : undefined}
          onClick={() => void toggleLike()}
          aria-label={stats.isLiked ? "Unlike" : "Like"}
          aria-pressed={stats.isLiked}
        >
          <Heart size={compact ? 16 : 20} strokeWidth={1.75} fill={stats.isLiked ? "currentColor" : "none"} />
          <span>{stats.likes}</span>
        </button>
        <button
          type="button"
          onClick={() => {
            setLoadingComments(true);
            setOpen(true);
          }}
          aria-label="Comments"
        >
          <MessageCircle size={compact ? 16 : 20} strokeWidth={1.75} />
          <span>{stats.comments}</span>
        </button>
      </div>

      {open ? (
        <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="Comments">
          <button type="button" className="sheet-backdrop" aria-label="Close" onClick={() => setOpen(false)} />
          <div className="sheet-panel">
            <div className="sheet-handle" aria-hidden />
            <div className="sheet-head">
              <h3 className="save-sheet-title">Comments</h3>
              <button type="button" className="sheet-done" onClick={() => setOpen(false)}>
                Close
              </button>
            </div>
            <div className="comment-list">
              {loadingComments ? <p className="search-status">Loading…</p> : null}
              {!loadingComments && comments.length === 0 ? (
                <p className="empty">No comments yet. Be the first.</p>
              ) : null}
              {comments.map((comment) => {
                const canDelete = me != null && (comment.authorId === me || ownerId === me);
                return (
                  <article key={comment.id} className="comment-row">
                    <div className="comment-copy">
                      <div className="comment-meta">
                        <strong>{comment.authorName}</strong>
                        <span>@{comment.authorUsername}</span>
                        <span>{ageText(comment.createdAt)}</span>
                      </div>
                      <p>{comment.body}</p>
                    </div>
                    {canDelete ? (
                      <button type="button" className="comment-delete" onClick={() => void remove(comment)}>
                        Delete
                      </button>
                    ) : null}
                  </article>
                );
              })}
            </div>
            <form className="comment-composer" onSubmit={(e) => void onSend(e)}>
              <input
                className="field"
                value={draft}
                onChange={(e) => setDraft(e.target.value)}
                placeholder="Add a comment"
                maxLength={500}
                aria-label="Comment"
              />
              <button type="submit" className="sheet-link is-strong" disabled={sending || draft.trim().length < 1}>
                {sending ? "…" : "Send"}
              </button>
            </form>
          </div>
        </div>
      ) : null}
    </>
  );
}
