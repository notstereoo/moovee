"use client";

import { FormEvent, useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { getCollectionItems, listMyCollections } from "@/lib/collections";
import { DEMO_MODE } from "@/lib/demo";
import { posterUrl, yearOf } from "@/lib/media";
import { publishCollection, publishReview } from "@/lib/posts";
import { setRating, upsertReview } from "@/lib/reviews";
import { createClient } from "@/lib/supabase/client";
import { filmsText } from "@/lib/themes";
import type { Collection, CollectionItem, Movie } from "@/lib/types";
import { toast } from "./Toast";

const MAX_CAPTION = 280;

type Mode = "pick" | "review" | "collection";

type SearchHit = Pick<Movie, "id" | "title" | "posterPath" | "releaseDate">;

async function searchTitles(query: string): Promise<SearchHit[]> {
  const base = process.env.NEXT_PUBLIC_TMDB_PROXY_URL?.replace(/\/$/, "");
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? "";
  if (!base) throw new Error("Catalog is not configured");
  const url = new URL(`${base}/search/movie`);
  url.searchParams.set("language", "en-US");
  url.searchParams.set("query", query);
  url.searchParams.set("include_adult", "false");
  url.searchParams.set("page", "1");
  const res = await fetch(url, {
    headers: {
      Accept: "application/json",
      apikey: key,
      Authorization: `Bearer ${key}`,
    },
  });
  if (!res.ok) throw new Error(`Search failed (${res.status})`);
  const raw = (await res.json()) as {
    results?: {
      id: number;
      title?: string;
      poster_path?: string | null;
      release_date?: string | null;
    }[];
  };
  return (raw.results ?? []).slice(0, 8).map((m) => ({
    id: m.id,
    title: m.title ?? "Untitled",
    posterPath: m.poster_path ?? null,
    releaseDate: m.release_date ?? null,
  }));
}

export function ComposePostButton({
  className,
  label = "New post",
  autoOpen = false,
}: {
  className?: string;
  label?: string;
  autoOpen?: boolean;
}) {
  const router = useRouter();
  const [open, setOpen] = useState(autoOpen);
  const [mode, setMode] = useState<Mode>("pick");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  // review
  const [query, setQuery] = useState("");
  const [hits, setHits] = useState<SearchHit[]>([]);
  const [searching, setSearching] = useState(false);
  const [movie, setMovie] = useState<SearchHit | null>(null);
  const [rating, setRatingLocal] = useState(0);
  const [reviewText, setReviewText] = useState("");
  const [caption, setCaption] = useState("");

  // collection
  const [collections, setCollections] = useState<Collection[]>([]);
  const [itemsById, setItemsById] = useState<Record<string, CollectionItem[]>>({});
  const [picked, setPicked] = useState<Collection | null>(null);
  const [loadingCols, setLoadingCols] = useState(false);

  function reset() {
    setMode("pick");
    setError(null);
    setBusy(false);
    setQuery("");
    setHits([]);
    setMovie(null);
    setRatingLocal(0);
    setReviewText("");
    setCaption("");
    setPicked(null);
  }

  function close() {
    setOpen(false);
    reset();
  }

  useEffect(() => {
    if (!open || mode !== "review") return;
    const q = query.trim();
    if (q.length < 2) {
      setHits([]);
      return;
    }
    let cancelled = false;
    const t = setTimeout(() => {
      setSearching(true);
      searchTitles(q)
        .then((list) => {
          if (!cancelled) setHits(list);
        })
        .catch(() => {
          if (!cancelled) setHits([]);
        })
        .finally(() => {
          if (!cancelled) setSearching(false);
        });
    }, 280);
    return () => {
      cancelled = true;
      clearTimeout(t);
    };
  }, [query, open, mode]);

  useEffect(() => {
    if (!open || mode !== "collection" || DEMO_MODE) return;
    let cancelled = false;
    (async () => {
      setLoadingCols(true);
      try {
        const supabase = createClient();
        const {
          data: { user },
        } = await supabase.auth.getUser();
        if (!user || cancelled) return;
        const mine = (await listMyCollections(supabase, user.id)).filter(
          (c) => !c.is_watch_later && !c.is_watched,
        );
        if (cancelled) return;
        setCollections(mine);
        const entries = await Promise.all(
          mine.map(async (c) => [c.id, await getCollectionItems(supabase, c.id)] as const),
        );
        if (!cancelled) setItemsById(Object.fromEntries(entries));
      } catch (err) {
        if (!cancelled) setError(err instanceof Error ? err.message : "Could not load collections");
      } finally {
        if (!cancelled) setLoadingCols(false);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [open, mode]);

  async function publishReviewPost(e: FormEvent) {
    e.preventDefault();
    if (!movie || rating < 1) {
      setError("Pick a title and a rating from 1 to 10");
      return;
    }
    if (caption.trim().length > MAX_CAPTION) {
      setError("The caption is too long.");
      return;
    }
    setBusy(true);
    setError(null);
    try {
      if (DEMO_MODE) {
        toast("Published");
        close();
        return;
      }
      const supabase = createClient();
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) throw new Error("Not signed in");
      const full: Movie = {
        id: movie.id,
        title: movie.title,
        overview: null,
        posterPath: movie.posterPath,
        backdropPath: null,
        releaseDate: movie.releaseDate,
        voteAverage: null,
        runtime: null,
        genres: null,
      };
      await setRating(supabase, user.id, full, rating);
      const body = reviewText.trim() || "Rated";
      const review = await upsertReview(supabase, user.id, full, body, false);
      await publishReview(supabase, user.id, review, {
        reviewID: review.id,
        movieID: full.id,
        title: full.title,
        year: yearOf(full),
        posterPath: full.posterPath,
        rating,
        text: reviewText.trim(),
      }, caption);
      toast("Review published");
      close();
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not publish");
    } finally {
      setBusy(false);
    }
  }

  async function publishCollectionPost(e: FormEvent) {
    e.preventDefault();
    if (!picked) {
      setError("Pick a collection");
      return;
    }
    if (caption.trim().length > MAX_CAPTION) {
      setError("The caption is too long.");
      return;
    }
    setBusy(true);
    setError(null);
    try {
      if (DEMO_MODE) {
        toast("Published");
        close();
        return;
      }
      const supabase = createClient();
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) throw new Error("Not signed in");
      let next = picked;
      if (!picked.is_public) {
        const { error: pubErr } = await supabase
          .from("collections")
          .update({ is_public: true })
          .eq("id", picked.id)
          .eq("owner_id", user.id);
        if (pubErr) throw pubErr;
        next = { ...picked, is_public: true };
      }
      const items = itemsById[picked.id] ?? [];
      await publishCollection(supabase, user.id, next, items, caption);
      toast("Collection published");
      close();
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not publish");
    } finally {
      setBusy(false);
    }
  }

  const remaining = MAX_CAPTION - caption.length;

  return (
    <>
      <button
        type="button"
        className={className ?? "btn-new-collection"}
        onClick={() => {
          reset();
          setOpen(true);
        }}
      >
        <span className="btn-new-collection-plus" aria-hidden>
          +
        </span>
        {label}
      </button>

      {open ? (
        <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="New post">
          <button type="button" className="sheet-backdrop" aria-label="Close" onClick={close} />
          <div className="sheet-panel create-sheet">
            <div className="sheet-handle" aria-hidden />
            <div className="sheet-head">
              <div>
                <p className="save-sheet-kicker">Feed</p>
                <h3 className="create-sheet-title">
                  {mode === "pick"
                    ? "New post"
                    : mode === "review"
                      ? "Publish a review"
                      : "Publish a collection"}
                </h3>
              </div>
              <button type="button" className="sheet-done" onClick={close}>
                Cancel
              </button>
            </div>

            <div className="create-sheet-body">
              {mode === "pick" ? (
                <div className="compose-pick">
                  <button type="button" className="compose-pick-card" onClick={() => setMode("review")}>
                    <span className="compose-pick-ico" aria-hidden>
                      ★
                    </span>
                    <span>
                      <strong>Review a title</strong>
                      <em>Rate a movie and share it in the feed</em>
                    </span>
                  </button>
                  <button
                    type="button"
                    className="compose-pick-card"
                    onClick={() => setMode("collection")}
                  >
                    <span className="compose-pick-ico" aria-hidden>
                      ▦
                    </span>
                    <span>
                      <strong>Share a collection</strong>
                      <em>Publish one of your public lists</em>
                    </span>
                  </button>
                </div>
              ) : null}

              {mode === "review" ? (
                <form onSubmit={publishReviewPost} className="compose-form">
                  {!movie ? (
                    <>
                      <label className="create-field">
                        <span>Search title</span>
                        <input
                          autoFocus
                          value={query}
                          onChange={(e) => setQuery(e.target.value)}
                          placeholder="Start typing a movie…"
                        />
                      </label>
                      {searching ? (
                        <p className="publish-hint">Searching…</p>
                      ) : hits.length > 0 ? (
                        <ul className="compose-hits">
                          {hits.map((hit) => {
                            const src = posterUrl(hit.posterPath, "w185");
                            return (
                              <li key={hit.id}>
                                <button
                                  type="button"
                                  className="compose-hit"
                                  onClick={() => {
                                    setMovie(hit);
                                    setQuery("");
                                    setHits([]);
                                  }}
                                >
                                  {src ? (
                                    // eslint-disable-next-line @next/next/no-img-element
                                    <img src={src} alt="" className="save-sheet-poster" />
                                  ) : (
                                    <span className="save-sheet-poster save-sheet-poster-empty" />
                                  )}
                                  <span className="min-w-0">
                                    <strong>{hit.title}</strong>
                                    <em>{yearOf(hit) ?? "—"}</em>
                                  </span>
                                </button>
                              </li>
                            );
                          })}
                        </ul>
                      ) : query.trim().length >= 2 ? (
                        <p className="publish-hint">No titles found</p>
                      ) : (
                        <p className="publish-hint">Find a movie to rate and publish</p>
                      )}
                    </>
                  ) : (
                    <>
                      <div className="save-sheet-movie">
                        {posterUrl(movie.posterPath, "w185") ? (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img
                            src={posterUrl(movie.posterPath, "w185")!}
                            alt=""
                            className="save-sheet-poster"
                          />
                        ) : (
                          <span className="save-sheet-poster save-sheet-poster-empty" />
                        )}
                        <div className="min-w-0">
                          <p className="create-sheet-title">{movie.title}</p>
                          <p className="save-sheet-meta">{yearOf(movie) ?? "—"}</p>
                          <button
                            type="button"
                            className="sheet-link"
                            onClick={() => setMovie(null)}
                          >
                            Change
                          </button>
                        </div>
                      </div>

                      <div className="compose-rating">
                        <span className="create-field">
                          <span>Rating</span>
                        </span>
                        <div className="compose-rating-row">
                          {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
                            <button
                              key={n}
                              type="button"
                              onClick={() => setRatingLocal(n)}
                              className={`compose-rating-btn${rating === n ? " is-on" : ""}`}
                            >
                              {n}
                            </button>
                          ))}
                        </div>
                      </div>

                      <label className="create-field">
                        <span>Review</span>
                        <textarea
                          value={reviewText}
                          onChange={(e) => setReviewText(e.target.value)}
                          placeholder="What did you think? (optional)"
                          rows={3}
                          maxLength={1000}
                        />
                      </label>

                      <label className="create-field">
                        <span>Caption</span>
                        <textarea
                          value={caption}
                          onChange={(e) => setCaption(e.target.value)}
                          placeholder="Say something to your followers (optional)"
                          rows={2}
                          maxLength={MAX_CAPTION + 40}
                        />
                      </label>
                      <p className={`publish-remaining${remaining < 0 ? " is-over" : ""}`}>
                        Characters left: {remaining}
                      </p>

                      {error ? <p className="create-error">{error}</p> : null}
                      <button
                        type="submit"
                        disabled={busy || rating < 1 || remaining < 0}
                        className="btn-create-submit"
                      >
                        {busy ? "Publishing…" : "Publish to feed"}
                      </button>
                      <button type="button" className="compose-back" onClick={() => setMode("pick")}>
                        ← Back
                      </button>
                    </>
                  )}
                </form>
              ) : null}

              {mode === "collection" ? (
                <form onSubmit={publishCollectionPost} className="compose-form">
                  {!picked ? (
                    <>
                      {loadingCols ? (
                        <p className="publish-hint">Loading collections…</p>
                      ) : collections.length === 0 ? (
                        <p className="publish-hint">
                          No collections yet — create one on the Collections tab first.
                        </p>
                      ) : (
                        <ul className="compose-hits">
                          {collections.map((c) => {
                            const items = itemsById[c.id] ?? [];
                            const cover =
                              posterUrl(c.cover_poster_path, "w185") ??
                              posterUrl(
                                items.find((i) => i.media?.poster_path)?.media?.poster_path ?? null,
                                "w185",
                              );
                            return (
                              <li key={c.id}>
                                <button
                                  type="button"
                                  className="compose-hit"
                                  onClick={() => setPicked(c)}
                                >
                                  {cover ? (
                                    // eslint-disable-next-line @next/next/no-img-element
                                    <img src={cover} alt="" className="save-sheet-poster" />
                                  ) : (
                                    <span className="save-sheet-poster save-sheet-poster-empty" />
                                  )}
                                  <span className="min-w-0">
                                    <strong>{c.title}</strong>
                                    <em>
                                      {filmsText(items.length)}
                                      {c.is_public ? "" : " · Private → public"}
                                    </em>
                                  </span>
                                </button>
                              </li>
                            );
                          })}
                        </ul>
                      )}
                      <button type="button" className="compose-back" onClick={() => setMode("pick")}>
                        ← Back
                      </button>
                    </>
                  ) : (
                    <>
                      <div className="save-sheet-movie">
                        {(() => {
                          const items = itemsById[picked.id] ?? [];
                          const cover =
                            posterUrl(picked.cover_poster_path, "w185") ??
                            posterUrl(
                              items.find((i) => i.media?.poster_path)?.media?.poster_path ?? null,
                              "w185",
                            );
                          return cover ? (
                            // eslint-disable-next-line @next/next/no-img-element
                            <img src={cover} alt="" className="save-sheet-poster" />
                          ) : (
                            <span className="save-sheet-poster save-sheet-poster-empty" />
                          );
                        })()}
                        <div className="min-w-0">
                          <p className="create-sheet-title">{picked.title}</p>
                          <p className="save-sheet-meta">
                            {filmsText((itemsById[picked.id] ?? []).length)}
                          </p>
                          <button
                            type="button"
                            className="sheet-link"
                            onClick={() => setPicked(null)}
                          >
                            Change
                          </button>
                        </div>
                      </div>

                      <label className="create-field">
                        <span>Caption</span>
                        <textarea
                          autoFocus
                          value={caption}
                          onChange={(e) => setCaption(e.target.value)}
                          placeholder="Say something about this collection (optional)"
                          rows={4}
                          maxLength={MAX_CAPTION + 40}
                        />
                      </label>
                      <p className={`publish-remaining${remaining < 0 ? " is-over" : ""}`}>
                        Characters left: {remaining}
                      </p>
                      <p className="publish-hint">
                        {picked.is_public
                          ? "Your followers will see this post in Following."
                          : "This collection is private. Publishing makes it public."}
                      </p>
                      {error ? <p className="create-error">{error}</p> : null}
                      <button
                        type="submit"
                        disabled={busy || remaining < 0}
                        className="btn-create-submit"
                      >
                        {busy ? "Publishing…" : "Publish to feed"}
                      </button>
                      <button type="button" className="compose-back" onClick={() => setMode("pick")}>
                        ← Back
                      </button>
                    </>
                  )}
                </form>
              ) : null}
            </div>
          </div>
        </div>
      ) : null}
    </>
  );
}
