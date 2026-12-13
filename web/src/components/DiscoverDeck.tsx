"use client";

import Link from "next/link";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import {
  Bookmark,
  Clock3,
  Filter,
  Share2,
  Sparkles,
  X,
} from "lucide-react";
import { SaveToCollection } from "./SaveToCollection";
import { toast } from "./Toast";
import {
  activeFilterCount,
  CERTIFICATIONS,
  clearSeen,
  effectiveFilter,
  emptyFilter,
  filterToDiscoverOpts,
  formatCertification,
  genresFor,
  LANGUAGES,
  loadSeen,
  markSeen,
  rememberTaste,
  topTasteGenre,
  type DiscoverFilter,
  type DiscoverSort,
} from "@/lib/discover";
import { DEMO_MODE } from "@/lib/demo";
import { communityRating } from "@/lib/reviews";
import {
  addMovieToCollection,
  ensureSystemCollections,
  listMyCollections,
} from "@/lib/collections";
import { posterUrl, yearOf } from "@/lib/media";
import { createClient } from "@/lib/supabase/client";
import { details, discover, searchPeople } from "@/lib/tmdb";
import type { Movie, Person } from "@/lib/types";

type Phase = "intro" | "loading" | "swiping" | "empty" | "failed";

type CardFacts = {
  runtime: number | null;
  genres: { id: number; name: string }[];
  certification: string | null;
  community: { average: number | null; votes: number };
};

const SWIPE_THRESHOLD = 110;

export function DiscoverDeck() {
  const [phase, setPhase] = useState<Phase>("intro");
  const [filter, setFilter] = useState<DiscoverFilter>(() => emptyFilter(false));
  const [queue, setQueue] = useState<Movie[]>([]);
  const [page, setPage] = useState(0);
  const [totalPages, setTotalPages] = useState(1);
  const [error, setError] = useState<string | null>(null);
  const [userId, setUserId] = useState<string | null>(null);
  const [facts, setFacts] = useState<Record<number, CardFacts>>({});
  const [selectedGenres, setSelectedGenres] = useState<number[]>([]);
  const [introSeries, setIntroSeries] = useState(false);
  const [filtersOpen, setFiltersOpen] = useState(false);
  const [saveOpen, setSaveOpen] = useState(false);
  const [drag, setDrag] = useState({ x: 0, y: 0 });
  const [flying, setFlying] = useState<"left" | "right" | null>(null);
  const [watchedIds, setWatchedIds] = useState<Set<number>>(new Set());

  const generation = useRef(0);
  const fetching = useRef(false);
  const dragOrigin = useRef<{ x: number; y: number } | null>(null);
  const queueRef = useRef(queue);
  const pageRef = useRef(page);
  const totalPagesRef = useRef(totalPages);
  const filterRef = useRef(filter);
  const userIdRef = useRef(userId);
  const watchedRef = useRef(watchedIds);

  useEffect(() => {
    queueRef.current = queue;
  }, [queue]);
  useEffect(() => {
    pageRef.current = page;
  }, [page]);
  useEffect(() => {
    totalPagesRef.current = totalPages;
  }, [totalPages]);
  useEffect(() => {
    filterRef.current = filter;
  }, [filter]);
  useEffect(() => {
    userIdRef.current = userId;
  }, [userId]);
  useEffect(() => {
    watchedRef.current = watchedIds;
  }, [watchedIds]);

  useEffect(() => {
    if (DEMO_MODE) {
      setUserId("demo");
      return;
    }
    const supabase = createClient();
    supabase.auth.getUser().then(({ data }) => {
      setUserId(data.user?.id ?? null);
    });
  }, []);

  const current = queue[0] ?? null;
  const currentFacts = current ? facts[current.id] : undefined;
  const activeCount = activeFilterCount(filter);

  const prefetchFacts = useCallback(async (movies: Movie[]) => {
    const need = movies.filter((m) => !facts[m.id]).slice(0, 3);
    await Promise.all(
      need.map(async (m) => {
        try {
          const [detail, community] = await Promise.all([
            details(m.id).catch(() => null),
            DEMO_MODE
              ? Promise.resolve({ average: m.voteAverage, votes: 12 })
              : communityRating(createClient(), m.id).catch(() => ({
                  average: null,
                  votes: 0,
                })),
          ]);
          setFacts((prev) => ({
            ...prev,
            [m.id]: {
              runtime: detail?.runtime ?? m.runtime,
              genres: detail?.genres ?? m.genres ?? [],
              certification: detail?.certification ?? null,
              community,
            },
          }));
        } catch {
          /* ignore */
        }
      }),
    );
  }, [facts]);

  const fetchMore = useCallback(async () => {
    if (fetching.current) return;
    const gen = generation.current;
    const curPage = pageRef.current;
    const curTotal = totalPagesRef.current;
    if (curPage !== 0 && curPage >= curTotal) {
      if (queueRef.current.length === 0) setPhase("empty");
      return;
    }

    fetching.current = true;
    try {
      const top = topTasteGenre(userIdRef.current);
      const eff = effectiveFilter(filterRef.current, top);
      const nextPage = curPage === 0 ? 1 + Math.floor(Math.random() * 4) : curPage + 1;
      const opts = filterToDiscoverOpts(eff);
      let result = await discover({ ...opts, page: nextPage } as Parameters<typeof discover>[0]);

      if (gen !== generation.current) return;

      let usedPage = nextPage;
      if (result.results.length === 0 && nextPage > 1) {
        result = await discover({ ...opts, page: 1 } as Parameters<typeof discover>[0]);
        usedPage = 1;
      }

      if (gen !== generation.current) return;
      setPage(usedPage);
      setTotalPages(Math.max(result.totalPages, usedPage));

      const seen = new Set(loadSeen(userIdRef.current));
      const known = new Set(queueRef.current.map((m) => m.id));
      const watched = watchedRef.current;

      const fresh = result.results.filter(
        (m) =>
          m.posterPath &&
          !seen.has(m.id) &&
          !known.has(m.id) &&
          !watched.has(m.id),
      );

      setQueue((prev) => {
        const next = [...prev, ...fresh];
        if (next.length === 0) {
          if (usedPage < Math.max(result.totalPages, usedPage)) {
            // will recurse below
          } else {
            setPhase("empty");
          }
        } else {
          setPhase("swiping");
          void prefetchFacts(next);
        }
        return next;
      });

      // If still empty and pages remain, keep fetching
      setTimeout(() => {
        if (gen !== generation.current) return;
        if (queueRef.current.length === 0 && usedPage < Math.max(result.totalPages, usedPage)) {
          void fetchMore();
        } else if (queueRef.current.length === 0) {
          setPhase("empty");
        }
      }, 0);
    } catch (e) {
      if (gen !== generation.current) return;
      if (queueRef.current.length === 0) {
        setError(e instanceof Error ? e.message : "Could not load movies");
        setPhase("failed");
      }
    } finally {
      if (gen === generation.current) fetching.current = false;
    }
  }, [prefetchFacts]);

  const reload = useCallback(
    async (nextFilter: DiscoverFilter) => {
      generation.current += 1;
      fetching.current = false;
      setFilter(nextFilter);
      filterRef.current = nextFilter;
      setQueue([]);
      setPage(0);
      setTotalPages(1);
      setError(null);
      setPhase("loading");
      setDrag({ x: 0, y: 0 });
      setFlying(null);

      if (!DEMO_MODE && userIdRef.current) {
        try {
          const supabase = createClient();
          await ensureSystemCollections(supabase, userIdRef.current);
          const cols = await listMyCollections(supabase, userIdRef.current);
          const watched = cols.find((c) => c.is_watched);
          if (watched) {
            const { getCollectionItems } = await import("@/lib/collections");
            const items = await getCollectionItems(supabase, watched.id);
            const ids = new Set(
              items.map((i) => (i.media_type === "tv" ? -i.tmdb_id : i.tmdb_id)),
            );
            setWatchedIds(ids);
            watchedRef.current = ids;
          }
        } catch {
          /* ignore */
        }
      }

      // Kick fetch after state settles
      setTimeout(() => {
        void fetchMore();
      }, 0);
    },
    [fetchMore],
  );

  function start(genres: number[], series: boolean) {
    const next = emptyFilter(series);
    next.genres = genres;
    void reload(next);
  }

  function backToIntro() {
    generation.current += 1;
    fetching.current = false;
    setQueue([]);
    setPhase("intro");
    setDrag({ x: 0, y: 0 });
    setFlying(null);
  }

  function advance(movie: Movie) {
    markSeen(userIdRef.current, movie.id);
    setQueue((prev) => {
      const next = prev.filter((m) => m.id !== movie.id);
      if (next.length === 0) {
        if (fetching.current || pageRef.current < totalPagesRef.current) {
          setPhase("loading");
        } else {
          setPhase("empty");
        }
      }
      if (next.length < 6) void fetchMore();
      void prefetchFacts(next);
      return next;
    });
    setDrag({ x: 0, y: 0 });
    setFlying(null);
  }

  async function watchLater() {
    if (!current) return;
    const movie = current;
    if (!DEMO_MODE && userIdRef.current) {
      try {
        const supabase = createClient();
        await ensureSystemCollections(supabase, userIdRef.current);
        const cols = await listMyCollections(supabase, userIdRef.current);
        const wl = cols.find((c) => c.is_watch_later);
        if (wl) await addMovieToCollection(supabase, wl.id, movie);
        rememberTaste(userIdRef.current, currentFacts?.genres ?? movie.genres);
        toast("Saved to Watch later");
      } catch {
        toast("Could not save");
      }
    } else {
      rememberTaste(userIdRef.current, currentFacts?.genres ?? movie.genres);
      toast("Saved to Watch later");
    }
    advance(movie);
  }

  function skip() {
    if (!current) return;
    advance(current);
  }

  function fly(side: "left" | "right") {
    if (flying || !current) return;
    setFlying(side);
    setDrag({ x: side === "right" ? 600 : -600, y: drag.y * 0.3 });
    window.setTimeout(() => {
      if (side === "right") void watchLater();
      else skip();
    }, 220);
  }

  function onPointerDown(e: React.PointerEvent) {
    if (flying || phase !== "swiping") return;
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
    dragOrigin.current = { x: e.clientX, y: e.clientY };
  }

  function onPointerMove(e: React.PointerEvent) {
    if (!dragOrigin.current || flying) return;
    setDrag({
      x: e.clientX - dragOrigin.current.x,
      y: e.clientY - dragOrigin.current.y,
    });
  }

  function onPointerUp(e: React.PointerEvent) {
    if (!dragOrigin.current || flying) return;
    const dx = e.clientX - dragOrigin.current.x;
    dragOrigin.current = null;
    if (dx > SWIPE_THRESHOLD) fly("right");
    else if (dx < -SWIPE_THRESHOLD) fly("left");
    else setDrag({ x: 0, y: 0 });
  }

  async function shareCurrent() {
    if (!current) return;
    const url = `${window.location.origin}/title/${current.id}`;
    try {
      if (navigator.share) {
        await navigator.share({ title: current.title, url });
      } else {
        await navigator.clipboard.writeText(url);
        toast("Link copied");
      }
    } catch {
      /* ignore cancel */
    }
  }

  const stampOpacity = Math.min(Math.abs(drag.x) / SWIPE_THRESHOLD, 1);
  const showLater = drag.x > SWIPE_THRESHOLD * 0.25;
  const showSkip = drag.x < -SWIPE_THRESHOLD * 0.25;

  const bgPoster = current?.posterPath
    ? posterUrl(current.posterPath, "w342")
    : null;

  return (
    <div className="discover-screen">
      {bgPoster && phase === "swiping" ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={bgPoster} alt="" className="discover-bg" />
      ) : null}
      <div className="discover-veil" />

      {phase !== "intro" ? (
        <div className="discover-top">
          <button type="button" className="glass-circle" onClick={backToIntro} aria-label="Change mood">
            <ChevronLeft />
          </button>
          <button
            type="button"
            className={`glass-circle${activeCount > 0 ? " is-on" : ""}`}
            onClick={() => setFiltersOpen(true)}
            aria-label="Filters"
          >
            <Filter size={20} />
            {activeCount > 0 ? <span className="discover-badge">{activeCount}</span> : null}
          </button>
        </div>
      ) : null}

      {phase === "intro" ? (
        <Intro
          series={introSeries}
          selected={selectedGenres}
          onSeries={(s) => {
            setIntroSeries(s);
            setSelectedGenres([]);
          }}
          onToggle={(id) =>
            setSelectedGenres((prev) =>
              prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id],
            )
          }
          onStart={() => start(selectedGenres, introSeries)}
        />
      ) : null}

      {phase === "loading" ? (
        <div className="discover-center">
          <div className="discover-spinner" />
        </div>
      ) : null}

      {phase === "failed" ? (
        <div className="discover-center empty">
          <p className="page-title" style={{ fontSize: 22 }}>
            Could not load movies
          </p>
          <p className="text-[var(--secondary)]">{error}</p>
          <button type="button" className="discover-cta mt-4" onClick={() => void reload(filter)}>
            Try again
          </button>
        </div>
      ) : null}

      {phase === "empty" ? (
        <div className="discover-center empty">
          <p className="page-title" style={{ fontSize: 22 }}>
            No more movies for these filters
          </p>
          <button
            type="button"
            className="discover-cta mt-4"
            onClick={() => {
              clearSeen(userId);
              void reload(filter);
            }}
          >
            Reset history
          </button>
        </div>
      ) : null}

      {phase === "swiping" && current ? (
        <div className="discover-deck">
          <div
            className="discover-card"
            style={{
              transform: `translate(${drag.x}px, ${drag.y * 0.3}px) rotate(${drag.x / 22}deg)`,
              transition: flying || !dragOrigin.current ? "transform 0.22s ease-in" : "none",
            }}
            onPointerDown={onPointerDown}
            onPointerMove={onPointerMove}
            onPointerUp={onPointerUp}
            onPointerCancel={onPointerUp}
          >
            {showLater ? (
              <span className="discover-stamp later" style={{ opacity: stampOpacity }}>
                WATCH LATER
              </span>
            ) : null}
            {showSkip ? (
              <span className="discover-stamp skip" style={{ opacity: stampOpacity }}>
                SKIP
              </span>
            ) : null}
            <Link href={`/title/${current.id}`} className="discover-card-link" draggable={false}>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={posterUrl(current.posterPath, "w500") ?? ""}
                alt={current.title}
                className="discover-poster"
                draggable={false}
              />
              <div className="discover-meta">
                <h2>{current.title}</h2>
                <p>
                  {[
                    current.id < 0 ? "Series" : "Movie",
                    yearOf(current),
                    currentFacts?.runtime
                      ? `${currentFacts.runtime} min`
                      : current.runtime
                        ? `${current.runtime} min`
                        : null,
                  ]
                    .filter(Boolean)
                    .join(" · ")}
                </p>
                <div className="discover-badges">
                  {formatCertification(currentFacts?.certification) ? (
                    <span>{formatCertification(currentFacts?.certification)}</span>
                  ) : null}
                  {current.voteAverage && current.voteAverage > 0 ? (
                    <span>★ {current.voteAverage.toFixed(1)}</span>
                  ) : null}
                  {currentFacts?.community.average != null ? (
                    <span>
                      ★ {Number(currentFacts.community.average).toFixed(1)}
                      {currentFacts.community.votes
                        ? ` · ${currentFacts.community.votes}`
                        : ""}
                    </span>
                  ) : null}
                </div>
                {(currentFacts?.genres ?? current.genres)?.length ? (
                  <p className="discover-genres">
                    {(currentFacts?.genres ?? current.genres ?? [])
                      .slice(0, 3)
                      .map((g) => g.name)
                      .join(" · ")}
                  </p>
                ) : null}
                {current.overview ? <p className="discover-overview">{current.overview}</p> : null}
              </div>
            </Link>
          </div>

          <div className="discover-actions">
            <button
              type="button"
              className="glass-circle text-[var(--red)]"
              style={{ width: 58, height: 58 }}
              aria-label="Not interested"
              onClick={() => fly("left")}
            >
              <X size={26} />
            </button>
            <button
              type="button"
              className="glass-circle"
              style={{ width: 46, height: 46 }}
              aria-label="Save to collection"
              onClick={() => setSaveOpen(true)}
            >
              <Bookmark size={18} />
            </button>
            <button
              type="button"
              className="glass-circle"
              style={{ width: 46, height: 46 }}
              aria-label="Share"
              onClick={() => void shareCurrent()}
            >
              <Share2 size={18} />
            </button>
            <button
              type="button"
              className="glass-circle text-[var(--green)]"
              style={{ width: 58, height: 58 }}
              aria-label="Watch later"
              onClick={() => fly("right")}
            >
              <Clock3 size={24} />
            </button>
          </div>

          <SaveToCollection
            movie={current}
            variant="controlled"
            open={saveOpen}
            onOpenChange={setSaveOpen}
          />
        </div>
      ) : null}

      {filtersOpen ? (
        <FilterSheet
          filter={filter}
          onClose={() => setFiltersOpen(false)}
          onApply={(next) => {
            setFiltersOpen(false);
            void reload(next);
          }}
        />
      ) : null}
    </div>
  );
}

function Intro({
  series,
  selected,
  onSeries,
  onToggle,
  onStart,
}: {
  series: boolean;
  selected: number[];
  onSeries: (s: boolean) => void;
  onToggle: (id: number) => void;
  onStart: () => void;
}) {
  const genres = useMemo(() => genresFor(series), [series]);
  return (
    <div className="discover-intro">
      <Sparkles className="mx-auto mb-3 text-[var(--tint)]" size={28} />
      <h1 className="page-title" style={{ textAlign: "center" }}>
        What do you want to watch today?
      </h1>
      <p className="mx-auto mt-2 max-w-md text-center text-[15px] text-[var(--secondary)]">
        Pick a mood or genre. Swipe right to save for later, left to skip.
      </p>
      <div className="segmented mx-auto mt-6 w-fit">
        <button type="button" className={!series ? "active" : undefined} onClick={() => onSeries(false)}>
          Movies
        </button>
        <button type="button" className={series ? "active" : undefined} onClick={() => onSeries(true)}>
          Series
        </button>
      </div>
      <div className="discover-chips">
        {genres.map((g) => {
          const on = selected.includes(g.id);
          return (
            <button
              key={g.id}
              type="button"
              className={`discover-chip${on ? " is-on" : ""}`}
              onClick={() => onToggle(g.id)}
            >
              {g.name}
            </button>
          );
        })}
      </div>
      <button type="button" className="discover-cta discover-start" onClick={onStart}>
        {selected.length === 0 ? "Surprise me" : "Show me movies"}
      </button>
    </div>
  );
}

function FilterSheet({
  filter,
  onClose,
  onApply,
}: {
  filter: DiscoverFilter;
  onClose: () => void;
  onApply: (f: DiscoverFilter) => void;
}) {
  const [draft, setDraft] = useState<DiscoverFilter>({ ...filter, genres: [...filter.genres] });
  const [castQuery, setCastQuery] = useState(filter.withCastName ?? "");
  const [castHits, setCastHits] = useState<Person[]>([]);
  const yearNow = new Date().getFullYear();
  const years = useMemo(
    () => Array.from({ length: yearNow - 1949 }, (_, i) => yearNow + 1 - i),
    [yearNow],
  );

  useEffect(() => {
    if (draft.series || castQuery.trim().length < 2) {
      setCastHits([]);
      return;
    }
    const t = window.setTimeout(() => {
      void searchPeople(castQuery.trim(), 1).then((r) => setCastHits(r.results.slice(0, 5)));
    }, 300);
    return () => window.clearTimeout(t);
  }, [castQuery, draft.series]);

  const genres = genresFor(draft.series);

  return (
    <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="Filters">
      <button type="button" className="sheet-backdrop" aria-label="Close" onClick={onClose} />
      <div className="sheet-panel discover-filter-sheet">
        <div className="sheet-handle" aria-hidden />
        <div className="sheet-head">
          <button type="button" className="sheet-link" onClick={onClose}>
            Cancel
          </button>
          <strong>Filters</strong>
          <button
            type="button"
            className="sheet-link"
            onClick={() => {
              const reset = emptyFilter(draft.series);
              setDraft(reset);
              setCastQuery("");
            }}
          >
            Reset
          </button>
        </div>

        <div className="discover-filter-body space-y-5 p-4">
          <div className="segmented w-full">
            <button
              type="button"
              className={!draft.series ? "active" : undefined}
              onClick={() =>
                setDraft((d) => ({
                  ...emptyFilter(false),
                  sort: d.sort,
                }))
              }
            >
              Movies
            </button>
            <button
              type="button"
              className={draft.series ? "active" : undefined}
              onClick={() =>
                setDraft((d) => ({
                  ...emptyFilter(true),
                  sort: d.sort === "boxOffice" ? "popularity" : d.sort,
                }))
              }
            >
              Series
            </button>
          </div>

          <section>
            <h3 className="mb-2 text-sm font-semibold">Genres</h3>
            <div className="discover-chips !mt-0">
              {genres.map((g) => {
                const on = draft.genres.includes(g.id);
                return (
                  <button
                    key={g.id}
                    type="button"
                    className={`discover-chip${on ? " is-on" : ""}`}
                    onClick={() =>
                      setDraft((d) => ({
                        ...d,
                        genres: on ? d.genres.filter((x) => x !== g.id) : [...d.genres, g.id],
                      }))
                    }
                  >
                    {g.name}
                  </button>
                );
              })}
            </div>
          </section>

          <section className="grid grid-cols-2 gap-3">
            <label className="text-sm">
              <span className="mb-1 block text-[var(--secondary)]">Year from</span>
              <select
                className="field"
                value={draft.yearFrom ?? ""}
                onChange={(e) =>
                  setDraft((d) => ({
                    ...d,
                    yearFrom: e.target.value ? Number(e.target.value) : null,
                  }))
                }
              >
                <option value="">Any</option>
                {years.map((y) => (
                  <option key={y} value={y}>
                    {y}
                  </option>
                ))}
              </select>
            </label>
            <label className="text-sm">
              <span className="mb-1 block text-[var(--secondary)]">Year to</span>
              <select
                className="field"
                value={draft.yearTo ?? ""}
                onChange={(e) =>
                  setDraft((d) => ({
                    ...d,
                    yearTo: e.target.value ? Number(e.target.value) : null,
                  }))
                }
              >
                <option value="">Any</option>
                {years.map((y) => (
                  <option key={y} value={y}>
                    {y}
                  </option>
                ))}
              </select>
            </label>
          </section>

          <label className="block text-sm">
            <span className="mb-1 block text-[var(--secondary)]">
              Min rating {draft.minRating > 0 ? draft.minRating.toFixed(1) : "Any"}
            </span>
            <input
              type="range"
              min={0}
              max={9}
              step={0.5}
              value={draft.minRating}
              onChange={(e) => setDraft((d) => ({ ...d, minRating: Number(e.target.value) }))}
              className="w-full"
            />
          </label>

          <label className="block text-sm">
            <span className="mb-1 block text-[var(--secondary)]">Length</span>
            <select
              className="field"
              value={
                draft.maxRuntime === 90
                  ? "90"
                  : draft.maxRuntime === 120
                    ? "120"
                    : draft.maxRuntime === 180
                      ? "180"
                      : "any"
              }
              onChange={(e) => {
                const v = e.target.value;
                setDraft((d) => ({
                  ...d,
                  minRuntime: null,
                  maxRuntime: v === "any" ? null : Number(v),
                }));
              }}
            >
              <option value="any">Any</option>
              <option value="90">Under 90 min</option>
              <option value="120">Under 2 h</option>
              <option value="180">Under 3 h</option>
            </select>
          </label>

          <label className="block text-sm">
            <span className="mb-1 block text-[var(--secondary)]">Language</span>
            <select
              className="field"
              value={draft.language ?? ""}
              onChange={(e) =>
                setDraft((d) => ({ ...d, language: e.target.value || null }))
              }
            >
              <option value="">Any</option>
              {LANGUAGES.map((l) => (
                <option key={l.code} value={l.code}>
                  {l.name}
                </option>
              ))}
            </select>
          </label>

          <label className="block text-sm">
            <span className="mb-1 block text-[var(--secondary)]">Sort</span>
            <select
              className="field"
              value={draft.sort}
              onChange={(e) =>
                setDraft((d) => ({ ...d, sort: e.target.value as DiscoverSort }))
              }
            >
              <option value="popularity">Popular</option>
              <option value="rating">Top rated</option>
              <option value="newest">Newest</option>
              {!draft.series ? <option value="boxOffice">Box office</option> : null}
            </select>
          </label>

          {!draft.series ? (
            <>
              <label className="block text-sm">
                <span className="mb-1 block text-[var(--secondary)]">Max age rating</span>
                <select
                  className="field"
                  value={draft.maxCertification ?? ""}
                  onChange={(e) =>
                    setDraft((d) => ({
                      ...d,
                      maxCertification: e.target.value || null,
                    }))
                  }
                >
                  <option value="">Any</option>
                  {CERTIFICATIONS.map((c) => (
                    <option key={c} value={c}>
                      {c}
                    </option>
                  ))}
                </select>
              </label>

              <div className="text-sm">
                <span className="mb-1 block text-[var(--secondary)]">Actor</span>
                <input
                  className="field"
                  value={castQuery}
                  placeholder="Search actor…"
                  onChange={(e) => {
                    setCastQuery(e.target.value);
                    if (!e.target.value) {
                      setDraft((d) => ({ ...d, withCast: null, withCastName: null }));
                    }
                  }}
                />
                {draft.withCastName ? (
                  <button
                    type="button"
                    className="mt-2 text-xs text-[var(--tint)]"
                    onClick={() => {
                      setCastQuery("");
                      setDraft((d) => ({ ...d, withCast: null, withCastName: null }));
                    }}
                  >
                    Clear {draft.withCastName}
                  </button>
                ) : null}
                {castHits.length > 0 ? (
                  <ul className="mt-2 space-y-1">
                    {castHits.map((p) => (
                      <li key={p.id}>
                        <button
                          type="button"
                          className="w-full rounded-lg px-2 py-1.5 text-left hover:bg-white/10"
                          onClick={() => {
                            setDraft((d) => ({
                              ...d,
                              withCast: p.id,
                              withCastName: p.name,
                            }));
                            setCastQuery(p.name);
                            setCastHits([]);
                          }}
                        >
                          {p.name}
                        </button>
                      </li>
                    ))}
                  </ul>
                ) : null}
              </div>
            </>
          ) : null}

          <button type="button" className="discover-cta w-full" onClick={() => onApply(draft)}>
            Apply
          </button>
        </div>
      </div>
    </div>
  );
}

function ChevronLeft() {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" aria-hidden>
      <path d="M15 6 9 12l6 6" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}
