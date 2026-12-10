"use client";

import { FormEvent, useEffect, useState, useTransition } from "react";
import { createClient } from "@/lib/supabase/client";
import { addComment, ageText, deleteComment, listComments } from "@/lib/posts";
import type { PostComment } from "@/lib/types";
import { toast } from "./Toast";

export function CommentsSheet({
  postId,
  viewerId,
  onClose,
}: {
  postId: string;
  viewerId: string | null;
  onClose: () => void;
}) {
  const [comments, setComments] = useState<PostComment[]>([]);
  const [text, setText] = useState("");
  const [loading, setLoading] = useState(true);
  const [pending, start] = useTransition();

  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const supabase = createClient();
        const rows = await listComments(supabase, postId);
        if (!cancelled) setComments(rows);
      } catch {
        if (!cancelled) toast("Could not load comments");
      } finally {
        if (!cancelled) setLoading(false);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [postId]);

  function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!viewerId || !text.trim()) return;
    start(async () => {
      try {
        const supabase = createClient();
        await addComment(supabase, viewerId, postId, text);
        const rows = await listComments(supabase, postId);
        setComments(rows);
        setText("");
      } catch (err) {
        toast(err instanceof Error ? err.message : "Could not send");
      }
    });
  }

  function onDelete(id: string) {
    start(async () => {
      try {
        const supabase = createClient();
        await deleteComment(supabase, id);
        setComments((prev) => prev.filter((c) => c.id !== id));
      } catch {
        toast("Could not delete");
      }
    });
  }

  return (
    <div className="fixed inset-0 z-[90] flex items-end justify-center bg-black/40 md:items-center">
      <button type="button" className="absolute inset-0" aria-label="Close" onClick={onClose} />
      <div className="relative z-[1] flex max-h-[70vh] w-full max-w-lg flex-col rounded-t-[24px] bg-[var(--bg-elevated)] md:rounded-[24px]">
        <div className="flex items-center justify-between border-b border-[var(--separator)] px-4 py-3">
          <h3 className="font-semibold">Comments</h3>
          <button type="button" className="text-sm font-semibold text-[var(--tint)]" onClick={onClose}>
            Done
          </button>
        </div>
        <div className="flex-1 space-y-3 overflow-y-auto px-4 py-3">
          {loading ? <p className="text-sm text-[var(--secondary)]">Loading…</p> : null}
          {!loading && comments.length === 0 ? (
            <p className="text-sm text-[var(--secondary)]">No comments yet</p>
          ) : null}
          {comments.map((c) => (
            <div key={c.id} className="flex gap-3">
              <div className="grid h-8 w-8 shrink-0 place-items-center rounded-full bg-[var(--bg-secondary)] text-xs font-bold">
                {c.authorName.slice(0, 1).toUpperCase()}
              </div>
              <div className="min-w-0 flex-1">
                <p className="text-sm">
                  <span className="font-semibold">{c.authorName}</span>{" "}
                  <span className="text-[var(--secondary)]">{ageText(c.created_at)}</span>
                </p>
                <p className="text-sm leading-relaxed">{c.text}</p>
                {viewerId === c.author_id ? (
                  <button
                    type="button"
                    className="mt-1 text-xs text-[var(--secondary)]"
                    disabled={pending}
                    onClick={() => onDelete(c.id)}
                  >
                    Delete
                  </button>
                ) : null}
              </div>
            </div>
          ))}
        </div>
        {viewerId ? (
          <form onSubmit={onSubmit} className="flex gap-2 border-t border-[var(--separator)] p-3">
            <input
              value={text}
              onChange={(e) => setText(e.target.value)}
              maxLength={500}
              placeholder="Add a comment"
              className="min-w-0 flex-1 rounded-full border border-[var(--separator)] bg-[var(--bg)] px-4 py-2 text-sm outline-none focus:border-[var(--tint)]"
            />
            <button
              type="submit"
              disabled={pending || !text.trim()}
              className="rounded-full bg-[var(--tint)] px-4 py-2 text-sm font-semibold text-white disabled:opacity-40"
            >
              Send
            </button>
          </form>
        ) : null}
      </div>
    </div>
  );
}
