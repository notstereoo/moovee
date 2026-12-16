"use client";

import { FormEvent, useEffect, useMemo, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import {
  addMovieToCollection,
  collectionIdsContainingMovie,
  createCollection,
  ensureSystemCollections,
  listMyCollections,
  removeMovieFromCollection,
} from "@/lib/collections";
import { DEMO_MODE, demoCollections } from "@/lib/demo";
import { posterUrl, yearOf } from "@/lib/media";
import type { Collection, Movie } from "@/lib/types";
import { toast } from "./Toast";

export function SaveToCollection({
  movie,
  variant = "button",
  open: controlledOpen,
  onOpenChange,
  onSaved,
}: {
  movie: Movie;
  variant?: "button" | "glass" | "controlled";
  open?: boolean;
  onOpenChange?: (open: boolean) => void;
  /** Вызывается после успешного добавления в подборку (как iOS savedElsewhere). */
  onSaved?: () => void;
}) {
  const [internalOpen, setInternalOpen] = useState(false);
  const open = variant === "controlled" ? Boolean(controlledOpen) : internalOpen;
  const setOpen = (value: boolean) => {
    if (variant === "controlled") onOpenChange?.(value);
    else setInternalOpen(value);
  };

  const [collections, setCollections] = useState<Collection[]>([]);
  const [savedIds, setSavedIds] = useState<Set<string>>(new Set());
  const [loading, setLoading] = useState(false);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [creating, setCreating] = useState(false);
  const [newTitle, setNewTitle] = useState("");
  const [createBusy, setCreateBusy] = useState(false);

  useEffect(() => {
    if (!open) {
      setCreating(false);
      setNewTitle("");
      return;
    }
    let cancelled = false;
    setLoading(true);
    (async () => {
      if (DEMO_MODE) {
        if (cancelled) return;
        const list = demoCollections.filter((c) => !c.is_watched);
        setCollections(list);
        setSavedIds(new Set());
        setLoading(false);
        return;
      }
      const supabase = createClient();
      const {
        data: { session },
      } = await supabase.auth.getSession();
      const user = session?.user;
      if (!user || cancelled) return;
      await ensureSystemCollections(supabase, user.id);
      const [list, ids] = await Promise.all([
        listMyCollections(supabase, user.id),
        collectionIdsContainingMovie(supabase, user.id, movie),
      ]);
      if (cancelled) return;
      setCollections(list.filter((c) => !c.is_watched));
      setSavedIds(ids);
      setLoading(false);
    })().catch(() => {
      if (!cancelled) {
        setLoading(false);
        toast("Could not load collections");
      }
    });
    return () => {
      cancelled = true;
    };
  }, [open, movie]);

  const ordered = useMemo(() => {
    const watchLater = collections.filter((c) => c.is_watch_later);
    const rest = collections.filter((c) => !c.is_watch_later);
    return [...watchLater, ...rest];
  }, [collections]);

  async function toggle(collection: Collection) {
    if (busyId) return;
    setBusyId(collection.id);
    const already = savedIds.has(collection.id);
    try {
      if (DEMO_MODE) {
        setSavedIds((prev) => {
          const next = new Set(prev);
          if (already) next.delete(collection.id);
          else next.add(collection.id);
          return next;
        });
        toast(already ? `Removed from ${collection.title}` : `Saved to ${collection.title}`);
        if (!already) onSaved?.();
        return;
      }
      const supabase = createClient();
      if (already) {
        await removeMovieFromCollection(supabase, collection.id, movie);
        setSavedIds((prev) => {
          const next = new Set(prev);
          next.delete(collection.id);
          return next;
        });
        toast(`Removed from ${collection.title}`);
      } else {
        await addMovieToCollection(supabase, collection.id, movie);
        setSavedIds((prev) => new Set(prev).add(collection.id));
        toast(`Saved to ${collection.title}`, {
          actionLabel: "Change",
          onAction: () => setOpen(true),
        });
        onSaved?.();
      }
    } catch (err) {
      toast(err instanceof Error ? err.message : "Failed to save");
    } finally {
      setBusyId(null);
    }
  }

  async function onCreate(e: FormEvent) {
    e.preventDefault();
    const title = newTitle.trim();
    if (!title || createBusy) return;
    setCreateBusy(true);
    try {
      if (DEMO_MODE) {
        toast("Demo mode — sign in to create");
        return;
      }
      const supabase = createClient();
      const {
        data: { session },
      } = await supabase.auth.getSession();
      const user = session?.user;
      if (!user) throw new Error("Not signed in");
      const collection = await createCollection(supabase, user.id, { title, isPublic: true });
      await addMovieToCollection(supabase, collection.id, movie);
      setCollections((prev) => [collection, ...prev]);
      setSavedIds((prev) => new Set(prev).add(collection.id));
      setCreating(false);
      setNewTitle("");
      toast(`Saved to ${collection.title}`);
      onSaved?.();
    } catch (err) {
      toast(err instanceof Error ? err.message : "Failed to create");
    } finally {
      setCreateBusy(false);
    }
  }

  const thumb = posterUrl(movie.posterPath, "w185");
  const year = yearOf(movie);

  return (
    <>
      {variant === "glass" ? (
        <button
          type="button"
          onClick={() => setOpen(true)}
          className="glass-circle text-lg font-light"
          aria-label="Save to collection"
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
        <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="Save to collection">
          <button type="button" className="sheet-backdrop" aria-label="Close" onClick={() => setOpen(false)} />
          <div className="sheet-panel save-sheet">
            <div className="sheet-handle" aria-hidden />
            <div className="sheet-head">
              <div className="save-sheet-movie">
                {thumb ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={thumb} alt="" className="save-sheet-poster" />
                ) : (
                  <div className="save-sheet-poster save-sheet-poster-empty" />
                )}
                <div className="min-w-0">
                  <p className="save-sheet-kicker">Save to</p>
                  <h3 className="save-sheet-title">{movie.title}</h3>
                  {year ? <p className="save-sheet-meta">{year}</p> : null}
                </div>
              </div>
              <button type="button" className="sheet-done" onClick={() => setOpen(false)}>
                Done
              </button>
            </div>

            <div className="save-sheet-body">
              {loading ? <p className="save-sheet-hint">Loading collections…</p> : null}

              {!loading ? (
                <ul className="save-list">
                  {ordered.map((c) => {
                    const on = savedIds.has(c.id);
                    return (
                      <li key={c.id}>
                        <button
                          type="button"
                          disabled={busyId === c.id}
                          onClick={() => toggle(c)}
                          className={`save-row${on ? " is-on" : ""}${c.is_watch_later ? " is-primary" : ""}`}
                        >
                          <span className={`save-row-icon${c.is_watch_later ? " is-later" : ""}`} aria-hidden>
                            {c.is_watch_later ? <BookmarkIcon /> : <StackIcon />}
                          </span>
                          <span className="save-row-copy">
                            <span className="save-row-name">{c.title}</span>
                            <span className="save-row-sub">
                              {c.is_watch_later
                                ? "Your watchlist"
                                : on
                                  ? "Already in this collection"
                                  : "Add to this collection"}
                            </span>
                          </span>
                          <span className={`save-check${on ? " is-on" : ""}`} aria-hidden>
                            {on ? <CheckIcon /> : <PlusIcon />}
                          </span>
                        </button>
                      </li>
                    );
                  })}
                </ul>
              ) : null}

              {!loading && ordered.length === 0 ? (
                <p className="save-sheet-hint">No collections yet — create one below.</p>
              ) : null}

              {creating ? (
                <form onSubmit={onCreate} className="save-create">
                  <input
                    autoFocus
                    required
                    value={newTitle}
                    onChange={(e) => setNewTitle(e.target.value)}
                    placeholder="Collection name"
                    className="save-create-input"
                    maxLength={80}
                  />
                  <div className="save-create-actions">
                    <button type="button" className="sheet-link" onClick={() => setCreating(false)}>
                      Cancel
                    </button>
                    <button type="submit" className="sheet-link is-strong" disabled={createBusy || !newTitle.trim()}>
                      {createBusy ? "…" : "Create & save"}
                    </button>
                  </div>
                </form>
              ) : (
                <button type="button" className="save-new" onClick={() => setCreating(true)}>
                  <span className="save-new-plus" aria-hidden>
                    +
                  </span>
                  New collection
                </button>
              )}
            </div>
          </div>
        </div>
      ) : null}
    </>
  );
}

function BookmarkIcon() {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden>
      <path
        d="M7 4.5h10a1.5 1.5 0 0 1 1.5 1.5v13.2l-6.5-3.4L5.5 19.2V6A1.5 1.5 0 0 1 7 4.5Z"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinejoin="round"
      />
    </svg>
  );
}

function StackIcon() {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden>
      <path
        d="M4.5 8.5 12 4.5l7.5 4-7.5 4-7.5-4Z"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinejoin="round"
      />
      <path d="M4.5 12.5 12 16.5l7.5-4" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round" />
      <path d="M4.5 16.5 12 20.5l7.5-4" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round" />
    </svg>
  );
}

function CheckIcon() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" aria-hidden>
      <path d="M5 12.5 10 17.5 19 7.5" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

function PlusIcon() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" aria-hidden>
      <path d="M12 5v14M5 12h14" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" />
    </svg>
  );
}
