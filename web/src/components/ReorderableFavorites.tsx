"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { Poster } from "./Poster";
import { toast } from "./Toast";
import { DEMO_MODE } from "@/lib/demo";
import { reorderFavoriteTitles } from "@/lib/favorites";
import { mediaParts } from "@/lib/media";
import { createClient } from "@/lib/supabase/client";
import type { Movie } from "@/lib/types";

export function ReorderableFavorites({ movies }: { movies: Movie[] }) {
  const router = useRouter();
  const [items, setItems] = useState(movies);
  const [dragIndex, setDragIndex] = useState<number | null>(null);
  const [pending, start] = useTransition();

  function persist(next: Movie[]) {
    if (DEMO_MODE) {
      toast("Demo mode — sign in to reorder");
      return;
    }
    start(async () => {
      try {
        const supabase = createClient();
        const {
          data: { session },
        } = await supabase.auth.getSession();
        const user = session?.user;
        if (!user) throw new Error("Not signed in");
        await reorderFavoriteTitles(
          supabase,
          user.id,
          next.map((m) => {
            const parts = mediaParts(m.id);
            return { mediaType: parts.mediaType, tmdbId: parts.tmdbId };
          }),
        );
        router.refresh();
      } catch (err) {
        toast(err instanceof Error ? err.message : "Could not reorder");
      }
    });
  }

  function applyOrder(from: number, to: number) {
    if (to < 0 || to >= items.length || from === to) return;
    const next = [...items];
    const [row] = next.splice(from, 1);
    next.splice(to, 0, row);
    setItems(next);
    persist(next);
  }

  function onDrop(to: number) {
    if (dragIndex == null) return;
    const from = dragIndex;
    setDragIndex(null);
    applyOrder(from, to);
  }

  return (
    <div className="space-y-3">
      <p className="text-xs text-[var(--secondary)]">
        Drag posters to reorder{pending ? " · Saving…" : ""}
      </p>
      <div className="grid grid-cols-3 gap-3 md:grid-cols-5">
        {items.map((movie, index) => (
          <div
            key={movie.id}
            className={`fav-reorder-item${dragIndex === index ? " is-dragging" : ""}`}
            draggable
            onDragStart={() => setDragIndex(index)}
            onDragOver={(e) => e.preventDefault()}
            onDrop={() => onDrop(index)}
            onDragEnd={() => setDragIndex(null)}
          >
            <Link href={`/title/${movie.id}`} className="block" draggable={false}>
              <Poster movie={movie} />
            </Link>
            <div className="fav-reorder-controls">
              <button
                type="button"
                aria-label="Move earlier"
                disabled={index === 0 || pending}
                onClick={() => applyOrder(index, index - 1)}
              >
                ↑
              </button>
              <button
                type="button"
                aria-label="Move later"
                disabled={index === items.length - 1 || pending}
                onClick={() => applyOrder(index, index + 1)}
              >
                ↓
              </button>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}
