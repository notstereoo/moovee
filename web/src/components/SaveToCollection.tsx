"use client";

import { useEffect, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { addMovieToCollection, listMyCollections } from "@/lib/collections";
import { DEMO_MODE, demoCollections } from "@/lib/demo";
import type { Collection, Movie } from "@/lib/types";

export function SaveToCollection({
  movie,
  variant = "button",
  open: controlledOpen,
  onOpenChange,
}: {
  movie: Movie;
  variant?: "button" | "glass" | "controlled";
  open?: boolean;
  onOpenChange?: (open: boolean) => void;
}) {
  const [internalOpen, setInternalOpen] = useState(false);
  const open = variant === "controlled" ? Boolean(controlledOpen) : internalOpen;
  const setOpen = (value: boolean) => {
    if (variant === "controlled") onOpenChange?.(value);
    else setInternalOpen(value);
  };

  const [collections, setCollections] = useState<Collection[]>([]);
  const [message, setMessage] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (!open) return;
    let cancelled = false;
    (async () => {
      if (DEMO_MODE) {
        if (!cancelled) setCollections(demoCollections.filter((c) => !c.is_watched));
        return;
      }
      const supabase = createClient();
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user || cancelled) return;
      const list = await listMyCollections(supabase, user.id);
      if (!cancelled) setCollections(list.filter((c) => !c.is_watched));
    })().catch(() => setMessage("Could not load collections"));
    return () => {
      cancelled = true;
    };
  }, [open]);

  async function save(collectionId: string, title: string) {
    setBusy(true);
    setMessage(null);
    try {
      if (DEMO_MODE) {
        setMessage(`Saved to ${title}`);
        setTimeout(() => setOpen(false), 350);
        return;
      }
      const supabase = createClient();
      await addMovieToCollection(supabase, collectionId, movie);
      setMessage(`Saved to ${title}`);
      setTimeout(() => setOpen(false), 350);
    } catch (err) {
      setMessage(err instanceof Error ? err.message : "Failed to save");
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      {variant === "glass" ? (
        <button
          type="button"
          onClick={() => setOpen(true)}
          className="glass-circle text-lg font-light"
          aria-label="Save"
        >
          +
        </button>
      ) : null}
      {variant === "button" ? (
        <button
          type="button"
          onClick={() => setOpen(true)}
          className="rounded-full bg-[var(--tint)] px-4 py-2 text-sm font-semibold text-white"
        >
          Save
        </button>
      ) : null}

      {open ? (
        <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/40 sm:items-center">
          <div className="max-h-[70vh] w-full max-w-lg overflow-auto rounded-t-[20px] bg-[var(--bg-elevated)] p-4 text-[var(--label)] sm:rounded-[20px]">
            <div className="mb-3 flex items-center justify-between">
              <h3 className="text-[17px] font-bold">Save to collection</h3>
              <button type="button" onClick={() => setOpen(false)} className="font-semibold text-[var(--tint)]">
                Done
              </button>
            </div>
            <ul className="divide-y divide-[var(--separator)]">
              {collections.map((c) => (
                <li key={c.id}>
                  <button
                    type="button"
                    disabled={busy}
                    onClick={() => save(c.id, c.title)}
                    className="flex w-full items-center justify-between px-1 py-3.5 text-left"
                  >
                    <span className="font-medium">
                      {c.title}
                      {c.is_watch_later ? (
                        <span className="ml-2 text-xs font-normal text-[var(--secondary)]">system</span>
                      ) : null}
                    </span>
                    <span className="text-[20px] font-light text-[var(--tint)]">+</span>
                  </button>
                </li>
              ))}
            </ul>
            {message ? <p className="mt-2 text-center text-sm text-[var(--secondary)]">{message}</p> : null}
          </div>
        </div>
      ) : null}
    </>
  );
}
