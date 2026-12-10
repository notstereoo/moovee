"use client";

import { FormEvent, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { DEMO_MODE } from "@/lib/demo";
import { yearOf } from "@/lib/media";
import { publishReview } from "@/lib/posts";
import { setRating, upsertReview } from "@/lib/reviews";
import type { Movie } from "@/lib/types";
import { toast } from "./Toast";

export function RatingForm({
  movie,
  initialRating,
  dark = false,
}: {
  movie: Movie;
  initialRating: number | null;
  dark?: boolean;
}) {
  const [rating, setLocalRating] = useState(initialRating ?? 0);
  const [body, setBody] = useState("");
  const [spoilers, setSpoilers] = useState(false);
  const [shareToFeed, setShareToFeed] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (rating < 1) {
      setMessage("Pick a rating from 1 to 10");
      return;
    }
    setBusy(true);
    setMessage(null);
    try {
      if (DEMO_MODE) {
        setMessage(shareToFeed ? "Published" : "Saved");
        return;
      }
      const supabase = createClient();
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) throw new Error("Not signed in");
      await setRating(supabase, user.id, movie, rating);

      if (body.trim() || shareToFeed) {
        const reviewText = body.trim() || "Rated";
        const review = await upsertReview(supabase, user.id, movie, reviewText, spoilers);
        if (shareToFeed) {
          await publishReview(supabase, user.id, review, {
            reviewID: review.id,
            movieID: movie.id,
            title: movie.title,
            year: yearOf(movie),
            posterPath: movie.posterPath,
            rating,
            text: body.trim(),
          });
          toast("Review published");
          setMessage("Published to feed");
          setShareToFeed(false);
        } else {
          setMessage("Saved");
        }
      } else {
        setMessage("Saved");
      }
      setBody("");
    } catch (err) {
      setMessage(err instanceof Error ? err.message : "Failed");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form
      onSubmit={onSubmit}
      className={`space-y-3 rounded-[12px] p-3 ${dark ? "bg-[#1c1c1e]" : "bg-[var(--bg-elevated)]"}`}
    >
      <h3 className="text-[17px] font-semibold">Your rating</h3>
      <div className="flex flex-wrap gap-1.5">
        {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
          <button
            key={n}
            type="button"
            onClick={() => setLocalRating(n)}
            className={`h-9 w-9 rounded-full text-sm font-semibold ${
              rating === n
                ? "bg-[var(--orange)] text-black"
                : dark
                  ? "bg-white/10 text-[var(--secondary)]"
                  : "bg-[var(--bg-secondary)] text-[var(--secondary)]"
            }`}
          >
            {n}
          </button>
        ))}
      </div>
      <textarea
        value={body}
        onChange={(e) => setBody(e.target.value)}
        placeholder="Optional review"
        rows={3}
        maxLength={1000}
        className={`w-full rounded-[12px] border-0 px-3 py-2 text-[15px] outline-none ${
          dark ? "bg-white/8 text-white placeholder:text-white/35" : "bg-[var(--bg)]"
        }`}
      />
      <label className="flex items-center gap-2 text-sm text-[var(--secondary)]">
        <input type="checkbox" checked={spoilers} onChange={(e) => setSpoilers(e.target.checked)} />
        Contains spoilers
      </label>
      <label
        className={`flex items-start gap-3 rounded-[12px] px-3 py-2.5 text-sm ${
          dark ? "bg-white/8 text-white/85" : "bg-[var(--bg)] text-[var(--label)]"
        }`}
      >
        <input
          type="checkbox"
          checked={shareToFeed}
          onChange={(e) => setShareToFeed(e.target.checked)}
          className="mt-0.5 accent-[var(--tint)]"
        />
        <span>
          <strong className="font-semibold">Publish to feed</strong>
          <em className={`mt-0.5 block text-xs not-italic ${dark ? "text-white/45" : "text-[var(--secondary)]"}`}>
            Friends and others will see your review in their feed
          </em>
        </span>
      </label>
      <button
        type="submit"
        disabled={busy}
        className="rounded-[10px] bg-[var(--tint)] px-4 py-2.5 text-sm font-semibold text-white disabled:opacity-60"
      >
        {busy ? "Saving…" : shareToFeed ? "Save & publish" : "Save rating"}
      </button>
      {message ? <p className="text-sm text-[var(--secondary)]">{message}</p> : null}
    </form>
  );
}
