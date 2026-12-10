"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { SaveToCollection } from "./SaveToCollection";
import { toast } from "./Toast";
import { createClient } from "@/lib/supabase/client";
import { toggleFavorite, toggleWatched } from "@/lib/favorites";
import { rememberFavoriteForBurst } from "@/lib/logoBurst";
import type { Movie } from "@/lib/types";

export function TitleActions({
  movie,
  viewerId,
  initiallyWatched = false,
  initiallyFavorite = false,
}: {
  movie: Movie;
  viewerId: string | null;
  initiallyWatched?: boolean;
  initiallyFavorite?: boolean;
}) {
  const router = useRouter();
  const [watched, setWatched] = useState(initiallyWatched);
  const [favorite, setFavorite] = useState(initiallyFavorite);
  const [pending, start] = useTransition();

  function onWatched() {
    if (!viewerId) return;
    const next = !watched;
    setWatched(next);
    start(async () => {
      try {
        const supabase = createClient();
        const result = await toggleWatched(supabase, viewerId, movie);
        setWatched(result);
        toast(result ? "Marked watched" : "Removed from Watched");
        router.refresh();
      } catch {
        setWatched(!next);
        toast("Could not update Watched");
      }
    });
  }

  function onFavorite() {
    if (!viewerId) return;
    const next = !favorite;
    setFavorite(next);
    start(async () => {
      try {
        const supabase = createClient();
        const result = await toggleFavorite(supabase, viewerId, movie);
        setFavorite(result);
        rememberFavoriteForBurst(movie.title, movie.genres, result);
        toast(result ? "Added to Favorites" : "Removed from Favorites");
        router.refresh();
      } catch {
        setFavorite(!next);
        toast("Could not update Favorites");
      }
    });
  }

  function scrollToRate() {
    document.getElementById("rate-panel")?.scrollIntoView({ behavior: "smooth", block: "start" });
  }

  return (
    <div className="flex items-center justify-center gap-[18px] md:justify-start">
      <button
        type="button"
        className={`glass-circle${watched ? " is-on text-[var(--green)]" : ""}`}
        title="Watched"
        aria-label="Watched"
        disabled={!viewerId || pending}
        onClick={onWatched}
      >
        <EyeIcon />
      </button>
      <SaveToCollection movie={movie} variant="glass" />
      <button
        type="button"
        className={`glass-circle text-[var(--pink)]${favorite ? " is-on" : ""}`}
        title="Favorite"
        aria-label="Favorite"
        disabled={!viewerId || pending}
        onClick={onFavorite}
      >
        <HeartIcon filled={favorite} />
      </button>
      <button
        type="button"
        className="glass-circle text-[var(--yellow)]"
        title="Rate"
        aria-label="Rate"
        onClick={scrollToRate}
      >
        <StarIcon />
      </button>
    </div>
  );
}

function EyeIcon() {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" aria-hidden>
      <path
        d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z"
        stroke="currentColor"
        strokeWidth="1.8"
      />
      <circle cx="12" cy="12" r="3" stroke="currentColor" strokeWidth="1.8" />
    </svg>
  );
}

function HeartIcon({ filled }: { filled?: boolean }) {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" aria-hidden>
      <path
        d="M12 21s-7.2-4.35-9.6-8.4C.6 9.3 2.1 6 5.4 6c1.8 0 3.15 1.05 3.9 2.1C10.05 7.05 11.4 6 13.2 6c3.3 0 4.8 3.3 3 6.6C14.4 16.65 12 21 12 21Z"
        fill={filled ? "currentColor" : "none"}
        stroke="currentColor"
        strokeWidth="1.8"
      />
    </svg>
  );
}

function StarIcon() {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor" aria-hidden>
      <path d="M12 2.5 14.9 9l6.6.6-5 4.3 1.5 6.5L12 17.8 5.9 20.4l1.5-6.5-5-4.3L9.1 9 12 2.5Z" />
    </svg>
  );
}
