"use client";

import { useRouter } from "next/navigation";
import { FormEvent, useEffect, useMemo, useRef, useState } from "react";
import { createClient } from "@/lib/supabase/client";
import {
  addMovieToCollection,
  collectionIdsContainingMovie,
  collectionTitle,
  createCollection,
  listMyCollections,
  removeMovieFromCollection,
  savedCollectionId,
} from "@/lib/collections";
import { DEMO_MODE, demoCollections } from "@/lib/demo";
import { posterUrl, yearOf } from "@/lib/media";
import { demoMembership, setMovieSaved, syncSavedOwner, useIsSaved } from "@/lib/savedStore";
import type { Collection, Movie } from "@/lib/types";
import { toast } from "./Toast";

let showDialog: ((movie: Movie) => void) | null = null;
const saving = new Set<number>();

/** Открыть выбор подборок для фильма. Диалог один на всё приложение (SaveDialogHost). */
export function openSaveDialog(movie: Movie) {
  showDialog?.(movie);
}

/** «+»: сразу в «Saved», без диалога. `true` — сохранено. */
export async function quickSave(movie: Movie): Promise<boolean> {
  if (saving.has(movie.id)) return false;
  saving.add(movie.id);
  try {
    if (DEMO_MODE) {
      for (const c of demoCollections) {
        if (c.is_watch_later) demoMembership.get(c.id)?.add(movie.id);
      }
    } else {
      const supabase = createClient();
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) {
        toast("Sign in to save");
        return false;
      }
      await addMovieToCollection(supabase, await savedCollectionId(supabase, user.id), movie);
    }
    setMovieSaved(movie.id, true);
    toast("Added to Saved", { actionLabel: "Change", onAction: () => openSaveDialog(movie) });
    return true;
  } catch {
    toast("Could not save");
    return false;
  } finally {
    saving.delete(movie.id);
  }
}

const LONG_PRESS_MS = 450;

/** «+», а у сохранённого — галочка. Долгое нажатие и галочка открывают подборки. */
export function SaveButton({ movie, className }: { movie: Movie; className: string }) {
  const saved = useIsSaved(movie.id);
  const timer = useRef<number | null>(null);
  const longPressed = useRef(false);

  function cancel() {
    if (timer.current != null) window.clearTimeout(timer.current);
    timer.current = null;
  }

  useEffect(() => cancel, []);

  return (
    <button
      type="button"
      className={`save-button ${className}${saved ? " is-saved" : ""}`}
      aria-label={saved ? "Saved — change collections" : "Save"}
      onPointerDown={(e) => {
        e.stopPropagation();
        longPressed.current = false;
        if (e.button !== 0) return;
        cancel();
        timer.current = window.setTimeout(() => {
          longPressed.current = true;
          openSaveDialog(movie);
        }, LONG_PRESS_MS);
      }}
      onPointerUp={cancel}
      onPointerLeave={cancel}
      onPointerCancel={cancel}
      onContextMenu={(e) => e.preventDefault()}
      onClick={(e) => {
        e.preventDefault();
        e.stopPropagation();
        cancel();
        // detail === 0 — нажатие с клавиатуры, долгого нажатия перед ним не было.
        const wasLong = longPressed.current && e.detail !== 0;
        longPressed.current = false;
        if (wasLong) return;
        if (saved) openSaveDialog(movie);
        else void quickSave(movie);
      }}
    >
      {saved ? <CheckIcon /> : "+"}
    </button>
  );
}

/** Диалог, которым управляет родитель (Discover и комнаты). */
export function SaveToCollection({
  movie,
  open,
  onOpenChange,
  onSaved,
}: {
  movie: Movie;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** Фильм добавлен в подборку; `wasSaved` — был ли он сохранён до открытия диалога. */
  onSaved?: (wasSaved: boolean) => void;
}) {
  return open ? (
    <SaveDialog key={movie.id} movie={movie} onClose={() => onOpenChange(false)} onSaved={onSaved} />
  ) : null;
}

export function SaveDialogHost() {
  const [movie, setMovie] = useState<Movie | null>(null);

  useEffect(() => {
    showDialog = setMovie;
    return () => {
      showDialog = null;
    };
  }, []);

  useEffect(() => {
    if (DEMO_MODE) return;
    const { data } = createClient().auth.onAuthStateChange((event, session) => {
      if (event === "INITIAL_SESSION") return;
      syncSavedOwner(session?.user.id ?? null);
    });
    return () => data.subscription.unsubscribe();
  }, []);

  return movie ? <SaveDialog key={movie.id} movie={movie} onClose={() => setMovie(null)} /> : null;
}

function SaveDialog({
  movie,
  onClose,
  onSaved,
}: {
  movie: Movie;
  onClose: () => void;
  onSaved?: (wasSaved: boolean) => void;
}) {
  const router = useRouter();
  const [collections, setCollections] = useState<Collection[]>([]);
  const [memberIds, setMemberIds] = useState<Set<string>>(new Set());
  const [loading, setLoading] = useState(true);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [confirmRemove, setConfirmRemove] = useState<Collection | null>(null);
  const [creating, setCreating] = useState(false);
  const [newTitle, setNewTitle] = useState("");
  const [createBusy, setCreateBusy] = useState(false);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      let list: Collection[];
      let ids: Set<string>;
      if (DEMO_MODE) {
        list = demoCollections;
        ids = new Set(
          list.filter((c) => demoMembership.get(c.id)?.has(movie.id)).map((c) => c.id),
        );
      } else {
        const supabase = createClient();
        const {
          data: { user },
        } = await supabase.auth.getUser();
        if (cancelled) return;
        if (!user) {
          toast("Sign in to save");
          onClose();
          return;
        }
        await savedCollectionId(supabase, user.id);
        [list, ids] = await Promise.all([
          listMyCollections(supabase, user.id),
          collectionIdsContainingMovie(supabase, user.id, movie),
        ]);
      }
      if (cancelled) return;
      const shown = list.filter((c) => !c.is_watched);
      setCollections(shown);
      const members = shown.filter((c) => ids.has(c.id));
      // Фильм в своей подборке считается сохранённым, даже если записи в «Saved» ещё нет.
      if (members.length > 0) members.push(...shown.filter((c) => c.is_watch_later));
      setMemberIds(new Set(members.map((c) => c.id)));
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
    // onClose меняется на каждый рендер, а загрузка нужна один раз на фильм.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [movie]);

  const ordered = useMemo(() => {
    const saved = collections.filter((c) => c.is_watch_later);
    const rest = collections.filter((c) => !c.is_watch_later);
    return [...saved, ...rest];
  }, [collections]);

  function changed(next: Set<string>) {
    setMemberIds(next);
    setMovieSaved(movie.id, next.size > 0);
    router.refresh();
  }

  /** Добавление в свою подборку кладёт фильм и в «Saved». */
  function withAdded(collection: Collection): Set<string> {
    const next = new Set(memberIds).add(collection.id);
    for (const c of collections) if (c.is_watch_later) next.add(c.id);
    return next;
  }

  function toggle(collection: Collection) {
    const on = memberIds.has(collection.id);
    const inOwn = collections.some((c) => !c.is_watch_later && memberIds.has(c.id));
    if (on && collection.is_watch_later && inOwn) setConfirmRemove(collection);
    else void apply(collection);
  }

  async function apply(collection: Collection) {
    if (busyId) return;
    setBusyId(collection.id);
    const on = memberIds.has(collection.id);
    const next = on
      ? collection.is_watch_later
        ? new Set<string>()
        : new Set([...memberIds].filter((id) => id !== collection.id))
      : withAdded(collection);
    try {
      if (DEMO_MODE) {
        for (const c of collections) {
          if (next.has(c.id)) demoMembership.get(c.id)?.add(movie.id);
          else demoMembership.get(c.id)?.delete(movie.id);
        }
      } else if (on) {
        await removeMovieFromCollection(createClient(), collection.id, movie);
      } else {
        await addMovieToCollection(createClient(), collection.id, movie);
      }
      changed(next);
      if (!on) onSaved?.(memberIds.size > 0);
      const name = collectionTitle(collection);
      toast(
        on
          ? `Removed from ${name}`
          : collection.is_watch_later
            ? `Added to ${name}`
            : `Saved to ${name}`,
      );
    } catch (err) {
      toast(err instanceof Error ? err.message : "Failed to save");
    } finally {
      setBusyId(null);
      setConfirmRemove(null);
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
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) throw new Error("Not signed in");
      const collection = await createCollection(supabase, user.id, { title, isPublic: true });
      await addMovieToCollection(supabase, collection.id, movie);
      setCollections((prev) => [collection, ...prev]);
      changed(withAdded(collection));
      onSaved?.(memberIds.size > 0);
      setCreating(false);
      setNewTitle("");
      toast(`Saved to ${collection.title}`);
    } catch (err) {
      toast(err instanceof Error ? err.message : "Failed to create");
    } finally {
      setCreateBusy(false);
    }
  }

  const thumb = posterUrl(movie.posterPath, "w185");
  const year = yearOf(movie);

  return (
    <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="Save to collection">
      <button type="button" className="sheet-backdrop" aria-label="Close" onClick={() => onClose()} />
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
          <button type="button" className="sheet-done" onClick={() => onClose()}>
            Done
          </button>
        </div>

        <div className="save-sheet-body">
          {loading ? <p className="save-sheet-hint">Loading collections…</p> : null}

          {!loading && confirmRemove ? (
            <div className="save-confirm" role="alertdialog" aria-label="Remove from Saved?">
              <p className="save-confirm-title">Remove from Saved?</p>
              <p className="save-sheet-hint">The movie will also be removed from your collections.</p>
              <div className="save-create-actions">
                <button type="button" className="sheet-link" onClick={() => setConfirmRemove(null)}>
                  Cancel
                </button>
                <button
                  type="button"
                  className="sheet-link is-strong is-danger"
                  disabled={busyId != null}
                  onClick={() => void apply(confirmRemove)}
                >
                  Remove
                </button>
              </div>
            </div>
          ) : null}

          {!loading && !confirmRemove ? (
            <ul className="save-list">
              {ordered.map((c) => {
                const on = memberIds.has(c.id);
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
                        <span className="save-row-name">{collectionTitle(c)}</span>
                        <span className="save-row-sub">
                          {c.is_watch_later
                            ? "Everything you save"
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

          {confirmRemove ? null : creating ? (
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
