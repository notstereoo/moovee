"use client";

import Link from "next/link";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import {
  Bookmark,
  Filter,
  Layers,
  Share2,
  Undo2,
  X,
} from "lucide-react";
import { DiscoverTunePanel } from "./DiscoverTunePanel";
import { SaveToCollection } from "./SaveToCollection";
import { toast } from "./Toast";
import {
  activeFilterCount,
  BROWSE_MILESTONES,
  browseToast,
  clearSeen,
  effectiveFilter,
  emptyFilter,
  filterToDiscoverOpts,
  formatCertification,
  formatRuntime,
  genreEmoji,
  genresFor,
  loadSeen,
  markSeen,
  rememberTaste,
  SAVE_STAMPS,
  SAVE_STREAK_MILESTONES,
  SKIP_STAMPS,
  streakToast,
  topTasteGenre,
  unmarkSeen,
  type DiscoverFilter,
} from "@/lib/discover";
import { DEMO_MODE } from "@/lib/demo";
import {
  addMovieToCollection,
  ensureSystemCollections,
  listMyCollections,
  removeMovieFromCollection,
} from "@/lib/collections";
import { posterUrl, yearOf } from "@/lib/media";
import { loadHiddenTitleIds, setTitleFeedback } from "@/lib/recommendations";
import { createClient } from "@/lib/supabase/client";
import { details, titleExtras, discover } from "@/lib/tmdb";
import type { Movie } from "@/lib/types";

type Phase = "intro" | "loading" | "swiping" | "empty" | "failed";
type UndoKind = "skip" | "save";
type Gesture = "idle" | "dragging" | "exiting" | "settling";

type CardFacts = {
  runtime: number | null;
  genres: { id: number; name: string }[];
  certification: string | null;
};

type Burst = {
  id: number;
  symbols: string[];
  style: "ring" | "scatter" | "rise" | "firework";
  seed: number;
  big: boolean;
};

type Trail = {
  id: number;
  symbol: string;
  x: number;
  y: number;
  size: number;
};

const SWIPE_THRESHOLD = 100;
const PREDICT_THRESHOLD = 260;
const EXIT_MS = 280;

const SAVE_SETS = [
  ["🔥", "💚", "🔖", "✨", "🎬", "💫", "⭐️"],
  ["💫", "⭐️", "🙌", "💖", "🍿", "🎯", "✅"],
  ["🎯", "✅", "💥", "🌟", "🎥", "🔥", "💚"],
];
const SKIP_SETS = [
  ["👋", "💨", "🙈", "➡️", "💤", "🙃", "🌀"],
  ["🙃", "🙅", "📉", "⏭️", "💭", "❄️", "👻"],
  ["😬", "👻", "🌀", "👉", "❄️", "💨", "👋"],
];

function pick<T>(arr: readonly T[]): T {
  return arr[Math.floor(Math.random() * arr.length)]!;
}

function shuffle<T>(arr: T[]): T[] {
  const out = [...arr];
  for (let i = out.length - 1; i > 0; i -= 1) {
    const j = Math.floor(Math.random() * (i + 1));
    [out[i], out[j]] = [out[j]!, out[i]!];
  }
  return out;
}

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
  const [changeMovie, setChangeMovie] = useState<Movie | null>(null);
  const [dragX, setDragX] = useState(0);
  const [gesture, setGesture] = useState<Gesture>("idle");
  const [exitDir, setExitDir] = useState<1 | -1>(1);
  const [watchedIds, setWatchedIds] = useState<Set<number>>(new Set());
  const [hiddenIds, setHiddenIds] = useState<Set<number>>(new Set());
  const [undo, setUndo] = useState<{ movie: Movie; kind: UndoKind } | null>(null);
  const [saveStreak, setSaveStreak] = useState(0);
  const [browseCount, setBrowseCount] = useState(0);
  const [saveStamp, setSaveStamp] = useState<string>(SAVE_STAMPS[0]);
  const [skipStamp, setSkipStamp] = useState<string>(SKIP_STAMPS[0]);
  const [bursts, setBursts] = useState<Burst[]>([]);
  const [trails, setTrails] = useState<Trail[]>([]);
  const [fireTick, setFireTick] = useState(0);
  const [bgA, setBgA] = useState<string | null>(null);
  const [bgB, setBgB] = useState<string | null>(null);
  const [bgShowA, setBgShowA] = useState(true);

  const generation = useRef(0);
  const fetching = useRef(false);
  const dragOrigin = useRef<number | null>(null);
  const didDrag = useRef(false);
  const lastTrailX = useRef(0);
  const burstId = useRef(0);
  const trailId = useRef(0);
  const factsRequested = useRef<Set<number>>(new Set());
  const exitTimer = useRef<number | null>(null);
  const queueRef = useRef(queue);
  const pageRef = useRef(page);
  const totalPagesRef = useRef(totalPages);
  const filterRef = useRef(filter);
  const userIdRef = useRef(userId);
  const watchedRef = useRef(watchedIds);
  const hiddenRef = useRef(hiddenIds);
  const factsRef = useRef(facts);
  const undoRef = useRef(undo);
  const saveStreakRef = useRef(saveStreak);
  const browseCountRef = useRef(browseCount);
  const dragXRef = useRef(dragX);
  const gestureRef = useRef(gesture);
  const bgShowARef = useRef(true);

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
    hiddenRef.current = hiddenIds;
  }, [hiddenIds]);
  useEffect(() => {
    factsRef.current = facts;
  }, [facts]);
  useEffect(() => {
    undoRef.current = undo;
  }, [undo]);
  useEffect(() => {
    saveStreakRef.current = saveStreak;
  }, [saveStreak]);
  useEffect(() => {
    browseCountRef.current = browseCount;
  }, [browseCount]);
  useEffect(() => {
    dragXRef.current = dragX;
  }, [dragX]);
  useEffect(() => {
    gestureRef.current = gesture;
  }, [gesture]);

  useEffect(() => {
    if (DEMO_MODE) {
      setUserId("demo");
      return;
    }
    const supabase = createClient();
    supabase.auth.getSession().then(({ data }) => {
      setUserId(data.session?.user?.id ?? null);
    });
  }, []);

  const current = queue[0] ?? null;
  const activeCount = activeFilterCount(filter);
  const displayDrag =
    gesture === "exiting" ? exitDir * 720 : gesture === "settling" ? 0 : dragX;

  const rollStamps = useCallback(() => {
    setSaveStamp(pick(SAVE_STAMPS));
    setSkipStamp(pick(SKIP_STAMPS));
  }, []);

  useEffect(() => {
    rollStamps();
  }, [current?.id, rollStamps]);

  // Backdrop crossfade — без remount/key.
  useEffect(() => {
    const next = current?.posterPath ? posterUrl(current.posterPath, "w342") : null;
    if (!next) return;
    if (bgShowARef.current) {
      if (bgA === next) return;
      setBgB(next);
      requestAnimationFrame(() => {
        bgShowARef.current = false;
        setBgShowA(false);
      });
    } else {
      if (bgB === next) return;
      setBgA(next);
      requestAnimationFrame(() => {
        bgShowARef.current = true;
        setBgShowA(true);
      });
    }
  }, [current?.posterPath, bgA, bgB]);

  const spawnBurst = useCallback((saving: boolean, big = false) => {
    const styles: Burst["style"][] = ["ring", "scatter", "rise", "firework"];
    const id = ++burstId.current;
    const burst: Burst = {
      id,
      symbols: shuffle(pick(saving ? SAVE_SETS : SKIP_SETS)),
      style: pick(styles),
      seed: Math.random(),
      big,
    };
    setBursts((prev) => [...prev, burst]);
    window.setTimeout(() => {
      setBursts((prev) => prev.filter((b) => b.id !== id));
    }, 900);
  }, []);

  const spawnFireBurst = useCallback(() => {
    for (let i = 0; i < 2; i += 1) {
      const id = ++burstId.current;
      const burst: Burst = {
        id,
        symbols: shuffle(["🔥", "🔥", "🧡", "✨", "💥", "🔥", "🌟", "🔥", "⚡️"]),
        style: pick(["rise", "scatter", "ring"] as const),
        seed: Math.random(),
        big: true,
      };
      setBursts((prev) => [...prev, burst]);
      window.setTimeout(() => {
        setBursts((prev) => prev.filter((b) => b.id !== id));
      }, 1200);
    }
  }, []);

  useEffect(() => {
    if (fireTick > 0) spawnFireBurst();
  }, [fireTick, spawnFireBurst]);

  useEffect(
    () => () => {
      if (exitTimer.current) window.clearTimeout(exitTimer.current);
    },
    [],
  );

  const prefetchFacts = useCallback(async (movies: Movie[]) => {
    const need = movies
      .filter((m) => !factsRef.current[m.id] && !factsRequested.current.has(m.id))
      .slice(0, 4);
    for (const m of need) factsRequested.current.add(m.id);
    await Promise.all(
      need.map(async (m) => {
        try {
          const [detail, extras] = await Promise.all([
            details(m.id).catch(() => null),
            titleExtras(m.id).catch(() => null),
          ]);
          setFacts((prev) => ({
            ...prev,
            [m.id]: {
              runtime: detail?.runtime ?? m.runtime,
              genres: detail?.genres ?? m.genres ?? [],
              certification: extras?.certification ?? null,
            },
          }));
        } catch {
          factsRequested.current.delete(m.id);
        }
      }),
    );
  }, []);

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
      const total = Math.max(1, result.totalPages);
      const pageNow = Math.min(usedPage, total);
      setPage(pageNow);
      setTotalPages(total);
      pageRef.current = pageNow;
      totalPagesRef.current = total;

      const seen = new Set(loadSeen(userIdRef.current));
      const known = new Set(queueRef.current.map((m) => m.id));
      const watched = watchedRef.current;
      const hidden = hiddenRef.current;

      const fresh = result.results.filter(
        (m) =>
          m.posterPath &&
          !seen.has(m.id) &&
          !known.has(m.id) &&
          !watched.has(m.id) &&
          !hidden.has(m.id),
      );

      const nextLen = queueRef.current.length + fresh.length;
      setQueue((prev) => {
        const next = [...prev, ...fresh];
        queueRef.current = next;
        if (next.length === 0) {
          if (pageNow >= total) setPhase("empty");
        } else {
          setPhase("swiping");
          void prefetchFacts(next);
        }
        return next;
      });

      if (nextLen === 0 && pageNow < total) {
        fetching.current = false;
        await fetchMore();
      } else if (nextLen > 0 && nextLen < 8 && pageNow < total) {
        fetching.current = false;
        await fetchMore();
      }
    } catch (e) {
      if (gen !== generation.current) return;
      if (queueRef.current.length === 0) {
        setError(e instanceof Error ? e.message : "Couldn’t load the deck");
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
      if (exitTimer.current) window.clearTimeout(exitTimer.current);
      setFilter(nextFilter);
      filterRef.current = nextFilter;
      setQueue([]);
      setPage(0);
      setTotalPages(1);
      setError(null);
      setPhase("loading");
      setDragX(0);
      setGesture("idle");
      setUndo(null);
      setSaveStreak(0);
      setBrowseCount(0);
      factsRequested.current = new Set();

      if (!DEMO_MODE && userIdRef.current) {
        try {
          const supabase = createClient();
          await ensureSystemCollections(supabase, userIdRef.current);
          const [cols, hidden] = await Promise.all([
            listMyCollections(supabase, userIdRef.current),
            loadHiddenTitleIds(supabase, userIdRef.current).catch(() => [] as number[]),
          ]);
          const hiddenSet = new Set(hidden);
          setHiddenIds(hiddenSet);
          hiddenRef.current = hiddenSet;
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

      window.setTimeout(() => {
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
    if (exitTimer.current) window.clearTimeout(exitTimer.current);
    setQueue([]);
    setPhase("intro");
    setDragX(0);
    setGesture("idle");
    setUndo(null);
    setSaveStreak(0);
    setBrowseCount(0);
  }

  function bumpBrowse() {
    const next = browseCountRef.current + 1;
    setBrowseCount(next);
    browseCountRef.current = next;
    if (BROWSE_MILESTONES.has(next)) {
      setFireTick((t) => t + 1);
      toast(browseToast(next));
    }
  }

  function bumpSaveStreak(movie: Movie) {
    rememberTaste(userIdRef.current, factsRef.current[movie.id]?.genres ?? movie.genres);
    const next = saveStreakRef.current + 1;
    setSaveStreak(next);
    saveStreakRef.current = next;
    if (SAVE_STREAK_MILESTONES.has(next)) toast(streakToast(next));
  }

  function advance(movie: Movie, kind: UndoKind) {
    setUndo({ movie, kind });
    undoRef.current = { movie, kind };
    markSeen(userIdRef.current, movie.id);
    bumpBrowse();
    setQueue((prev) => {
      const next = prev.filter((m) => m.id !== movie.id);
      queueRef.current = next;
      if (next.length === 0) {
        if (fetching.current || pageRef.current < totalPagesRef.current) setPhase("loading");
        else setPhase("empty");
      }
      if (next.length < 8) void fetchMore();
      void prefetchFacts(next);
      return next;
    });
  }

  async function persistSave(movie: Movie) {
    if (DEMO_MODE || !userIdRef.current) return;
    try {
      const supabase = createClient();
      await ensureSystemCollections(supabase, userIdRef.current);
      const cols = await listMyCollections(supabase, userIdRef.current);
      const wl = cols.find((c) => c.is_watch_later);
      if (wl) await addMovieToCollection(supabase, wl.id, movie);
    } catch {
      toast("Could not save");
    }
  }

  async function persistSkip(movie: Movie) {
    if (DEMO_MODE || !userIdRef.current) return;
    try {
      const supabase = createClient();
      await setTitleFeedback(supabase, {
        movieId: movie.id,
        hidden: true,
        title: movie.title,
        posterPath: movie.posterPath,
      });
      setHiddenIds((prev) => {
        const next = new Set(prev);
        next.add(movie.id);
        hiddenRef.current = next;
        return next;
      });
    } catch {
      /* local seen still advances */
    }
  }

  function saveNow() {
    const movie = queueRef.current[0];
    if (!movie) return;
    bumpSaveStreak(movie);
    advance(movie, "save");
    void persistSave(movie);
  }

  function skipNow() {
    const movie = queueRef.current[0];
    if (!movie) return;
    setSaveStreak(0);
    saveStreakRef.current = 0;
    advance(movie, "skip");
    void persistSkip(movie);
  }

  function savedElsewhere() {
    const movie = queueRef.current[0];
    if (!movie) return;
    bumpSaveStreak(movie);
    advance(movie, "save");
  }

  async function undoLast() {
    const item = undoRef.current;
    if (!item || gestureRef.current === "exiting") return;
    if (item.kind === "skip") {
      if (!DEMO_MODE && userIdRef.current) {
        try {
          const supabase = createClient();
          await setTitleFeedback(supabase, {
            movieId: item.movie.id,
            hidden: false,
            title: item.movie.title,
            posterPath: item.movie.posterPath,
          });
        } catch {
          /* ignore */
        }
      }
      setHiddenIds((prev) => {
        const next = new Set(prev);
        next.delete(item.movie.id);
        hiddenRef.current = next;
        return next;
      });
    } else if (!DEMO_MODE && userIdRef.current) {
      try {
        const supabase = createClient();
        await ensureSystemCollections(supabase, userIdRef.current);
        const cols = await listMyCollections(supabase, userIdRef.current);
        const wl = cols.find((c) => c.is_watch_later);
        if (wl) await removeMovieFromCollection(supabase, wl.id, item.movie);
      } catch {
        /* ignore */
      }
      if (saveStreakRef.current > 0) {
        const next = saveStreakRef.current - 1;
        setSaveStreak(next);
        saveStreakRef.current = next;
      }
    }
    unmarkSeen(userIdRef.current, item.movie.id);
    if (browseCountRef.current > 0) {
      const next = browseCountRef.current - 1;
      setBrowseCount(next);
      browseCountRef.current = next;
    }
    setQueue((prev) => {
      const next = [item.movie, ...prev.filter((m) => m.id !== item.movie.id)];
      queueRef.current = next;
      return next;
    });
    setUndo(null);
    undoRef.current = null;
    setPhase("swiping");
    void prefetchFacts([item.movie, ...queueRef.current]);
  }

  function commit(direction: 1 | -1) {
    if (gestureRef.current === "exiting" || gestureRef.current === "settling") return;
    if (!queueRef.current[0]) return;
    setExitDir(direction);
    setGesture("exiting");
    gestureRef.current = "exiting";
    setDragX(direction * 720);
    spawnBurst(direction > 0);
    spawnBurst(direction > 0);

    if (exitTimer.current) window.clearTimeout(exitTimer.current);
    exitTimer.current = window.setTimeout(() => {
      // settling: advance + drag=0 без transition на новой фронтальной
      setGesture("settling");
      gestureRef.current = "settling";
      setDragX(0);
      if (direction > 0) saveNow();
      else skipNow();
      lastTrailX.current = 0;
      requestAnimationFrame(() => {
        setGesture("idle");
        gestureRef.current = "idle";
      });
    }, EXIT_MS);
  }

  function maybeTrail(clientX: number, clientY: number, saving: boolean) {
    if (Math.abs(dragXRef.current) < SWIPE_THRESHOLD * 0.35) return;
    if (Math.abs(clientX - lastTrailX.current) < 28) return;
    lastTrailX.current = clientX;
    const id = ++trailId.current;
    const rect = document.querySelector(".discover-deck-stage")?.getBoundingClientRect();
    const x = clientX - (rect?.left ?? 0);
    const y = clientY - (rect?.top ?? 0);
    const particle: Trail = {
      id,
      symbol: pick(saving ? ["✨", "💚", "🔥", "⭐️"] : ["💨", "👋", "❄️", "🌀"]),
      x,
      y,
      size: 16 + Math.random() * 10,
    };
    setTrails((prev) => [...prev, particle]);
    window.setTimeout(() => {
      setTrails((prev) => prev.filter((t) => t.id !== id));
    }, 480);
  }

  function onPointerDown(e: React.PointerEvent) {
    if (gestureRef.current === "exiting" || gestureRef.current === "settling") return;
    if (phase !== "swiping") return;
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
    dragOrigin.current = e.clientX;
    didDrag.current = false;
    setGesture("dragging");
    gestureRef.current = "dragging";
  }

  function onPointerMove(e: React.PointerEvent) {
    if (dragOrigin.current == null || gestureRef.current !== "dragging") return;
    const dx = e.clientX - dragOrigin.current;
    if (Math.abs(dx) > 8) didDrag.current = true;
    setDragX(dx);
    maybeTrail(e.clientX, e.clientY, dx > 0);
  }

  function onPointerUp(e: React.PointerEvent) {
    if (dragOrigin.current == null || gestureRef.current !== "dragging") return;
    const dx = e.clientX - dragOrigin.current;
    dragOrigin.current = null;
    const predicted = dx * 1.35;
    if (dx > SWIPE_THRESHOLD || predicted > PREDICT_THRESHOLD) commit(1);
    else if (dx < -SWIPE_THRESHOLD || predicted < -PREDICT_THRESHOLD) commit(-1);
    else {
      setGesture("idle");
      gestureRef.current = "idle";
      setDragX(0);
      lastTrailX.current = 0;
    }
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
      /* cancel */
    }
  }

  const progress = Math.max(-1, Math.min(1, displayDrag / SWIPE_THRESHOLD));
  const glow = Math.abs(progress);
  const showLater = progress > 0.2;
  const showSkip = progress < -0.2;
  const stampT = (p: number) => Math.max(0, Math.min(1, (p - 0.2) / 0.8));
  const busy = gesture === "exiting" || gesture === "settling";
  const frontScale = gesture === "settling" ? 0.97 : 1 - 0.015 * glow;

  const deckColumn = phase === "swiping" && current ? (
    <div className="discover-deck">
      <div className="discover-deck-stage">
        {queue.slice(0, 2).map((movie, index) => {
          const isFront = index === 0;
          return (
            <div
              key={movie.id}
              className={`discover-slide${isFront ? " is-front" : " is-back"}${
                isFront && glow > 0.08 ? (progress > 0 ? " tint-save" : " tint-skip") : ""
              }${isFront ? ` gesture-${gesture}` : ""}`}
              style={
                isFront
                  ? ({
                      "--drag-x": `${displayDrag}px`,
                      "--drag-rot": `${displayDrag / 28}deg`,
                      "--drag-scale": String(frontScale),
                      "--tint-opacity": String(0.1 + 0.22 * glow),
                    } as React.CSSProperties)
                  : undefined
              }
              onPointerDown={isFront && !busy ? onPointerDown : undefined}
              onPointerMove={isFront && !busy ? onPointerMove : undefined}
              onPointerUp={isFront && !busy ? onPointerUp : undefined}
              onPointerCancel={isFront && !busy ? onPointerUp : undefined}
              aria-hidden={!isFront}
            >
              {isFront && showLater ? (
                <span
                  className="discover-stamp later"
                  style={{
                    opacity: 0.45 + 0.55 * stampT(progress),
                    transform: `rotate(-14deg) scale(${0.8 + 0.35 * stampT(progress)})`,
                  }}
                >
                  {saveStamp}
                </span>
              ) : null}
              {isFront && showSkip ? (
                <span
                  className="discover-stamp skip"
                  style={{
                    opacity: 0.45 + 0.55 * stampT(-progress),
                    transform: `rotate(14deg) scale(${0.8 + 0.35 * stampT(-progress)})`,
                  }}
                >
                  {skipStamp}
                </span>
              ) : null}
              <DiscoverCard
                movie={movie}
                facts={facts[movie.id]}
                href={isFront ? `/title/${movie.id}` : undefined}
                shouldBlockNav={isFront ? () => didDrag.current : undefined}
              />
            </div>
          );
        })}

        {trails.map((t) => (
          <span
            key={t.id}
            className="discover-trail"
            style={{ left: t.x, top: t.y, fontSize: t.size }}
          >
            {t.symbol}
          </span>
        ))}

        {bursts.map((b) => (
          <EmojiBurst key={b.id} burst={b} />
        ))}
      </div>

      <div className="discover-actions">
        <button
          type="button"
          className="glass-circle discover-act discover-act-lg text-[var(--red)]"
          aria-label="Not interested"
          disabled={busy}
          onClick={() => commit(-1)}
        >
          <X size={22} strokeWidth={2.5} />
        </button>
        <button
          type="button"
          className="glass-circle discover-act"
          style={{ opacity: undo ? 1 : 0.35 }}
          aria-label="Undo"
          disabled={!undo || busy}
          onClick={() => void undoLast()}
        >
          <Undo2 size={16} />
        </button>
        <button
          type="button"
          className="glass-circle discover-act"
          aria-label="Save to collection"
          disabled={busy}
          onClick={() => setSaveOpen(true)}
        >
          <Layers size={16} />
        </button>
        <button
          type="button"
          className="glass-circle discover-act"
          aria-label="Share"
          disabled={busy}
          onClick={() => void shareCurrent()}
        >
          <Share2 size={16} />
        </button>
        <button
          type="button"
          className="glass-circle discover-act discover-act-lg text-[var(--green)]"
          aria-label="Save"
          disabled={busy}
          onClick={() => commit(1)}
        >
          <Bookmark size={20} fill="currentColor" />
        </button>
      </div>
    </div>
  ) : null;

  const showTuneDesktop = phase !== "intro";

  return (
    <div className={`discover-screen${phase === "swiping" ? " is-swiping" : ""}`}>
      <div className="discover-backdrop" aria-hidden>
        {bgA ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={bgA} alt="" className={`discover-bg${bgShowA ? " is-on" : ""}`} />
        ) : null}
        {bgB ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={bgB} alt="" className={`discover-bg${!bgShowA ? " is-on" : ""}`} />
        ) : null}
        <div className="discover-veil" />
        <div className="discover-blob discover-blob-a" />
        <div className="discover-blob discover-blob-b" />
        <div className="discover-blob discover-blob-c" />
      </div>

      {phase !== "intro" ? (
        <div className="discover-top">
          <div className="discover-top-left">
            <button type="button" className="glass-circle" onClick={backToIntro} aria-label="Change mood">
              <ChevronLeft />
            </button>
            <button
              type="button"
              className={`glass-circle discover-filter-btn discover-filter-mobile${activeCount > 0 ? " is-on" : ""}`}
              onClick={() => setFiltersOpen(true)}
              aria-label="Filters"
            >
              <Filter size={20} />
              {activeCount > 0 ? <span className="discover-badge">{activeCount}</span> : null}
            </button>
          </div>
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
      ) : (
        <div
          className={`discover-scene${
            phase === "empty" || phase === "failed" ? " is-empty" : ""
          }`}
        >
          <div className="discover-scene-main">
            {phase === "loading" ? (
              <div className="discover-center">
                <div className="discover-spinner" />
              </div>
            ) : null}

            {phase === "failed" ? (
              <div className="discover-center empty">
                <p className="discover-msg-title">Couldn’t load the deck</p>
                <p className="discover-msg-text">{error}</p>
                <div className="discover-msg-actions">
                  <button type="button" className="discover-cta" onClick={() => void reload(filter)}>
                    Try again
                  </button>
                </div>
              </div>
            ) : null}

            {phase === "empty" ? (
              <div className="discover-center empty">
                <p className="discover-msg-title">Deck’s empty</p>
                <p className="discover-msg-text">
                  These vibes ran dry. Shake the filters or wipe history.
                </p>
                <div className="discover-msg-actions">
                  <button
                    type="button"
                    className="discover-cta discover-filter-mobile"
                    onClick={() => setFiltersOpen(true)}
                  >
                    Tweaks
                  </button>
                  <button
                    type="button"
                    className="discover-cta discover-cta-dim"
                    onClick={() => {
                      clearSeen(userId);
                      void reload(filter);
                    }}
                  >
                    Reset history
                  </button>
                </div>
              </div>
            ) : null}

            {phase === "swiping" ? deckColumn : null}
          </div>

          {showTuneDesktop ? (
            <aside className="discover-scene-tune" aria-label="Tune it">
              <DiscoverTunePanel
                filter={filter}
                onApply={(next) => {
                  void reload(next);
                }}
              />
            </aside>
          ) : null}
        </div>
      )}

      {(changeMovie || current) && (
        <SaveToCollection
          movie={changeMovie ?? current!}
          variant="controlled"
          open={saveOpen}
          onOpenChange={(open) => {
            setSaveOpen(open);
            if (!open) setChangeMovie(null);
          }}
          onSaved={() => {
            if (changeMovie) return;
            setSaveOpen(false);
            savedElsewhere();
          }}
        />
      )}

      {filtersOpen ? (
        <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="Tune it">
          <button
            type="button"
            className="sheet-backdrop"
            aria-label="Close"
            onClick={() => setFiltersOpen(false)}
          />
          <div className="sheet-panel discover-filter-sheet">
            <div className="sheet-handle" aria-hidden />
            <div className="sheet-head">
              <button type="button" className="sheet-link" onClick={() => setFiltersOpen(false)}>
                Cancel
              </button>
              <strong>Tune it</strong>
              <span className="sheet-link" style={{ visibility: "hidden" }}>
                —
              </span>
            </div>
            <DiscoverTunePanel
              filter={filter}
              embedded
              onApply={(next) => {
                setFiltersOpen(false);
                void reload(next);
              }}
            />
          </div>
        </div>
      ) : null}
    </div>
  );
}

function DiscoverCard({
  movie,
  facts,
  href,
  shouldBlockNav,
}: {
  movie: Movie;
  facts?: CardFacts;
  href?: string;
  shouldBlockNav?: () => boolean;
}) {
  const poster = posterUrl(movie.posterPath, "w780");
  const meta = [
    movie.id < 0 ? "Series" : "Movie",
    yearOf(movie),
    formatRuntime(facts?.runtime ?? movie.runtime),
  ]
    .filter(Boolean)
    .join(" · ");
  const cert = formatCertification(facts?.certification);
  const genres = (facts?.genres ?? movie.genres ?? []).slice(0, 3).map((g) => g.name).filter(Boolean);

  const body = (
    <>
      {poster ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={poster} alt="" className="discover-poster" draggable={false} />
      ) : (
        <div className="discover-poster-fallback">🎬</div>
      )}
      <div className="discover-meta-overlay">
        <h2>{movie.title}</h2>
        <p className="discover-meta-line">
          <span>{meta}</span>
          {cert ? <span className="discover-cert">{cert}</span> : null}
          {movie.voteAverage && movie.voteAverage > 0 ? (
            <span className="discover-vote">★ {movie.voteAverage.toFixed(1)}</span>
          ) : null}
        </p>
        {genres.length ? <p className="discover-genres">{genres.join(" · ")}</p> : null}
        {movie.overview ? <p className="discover-overview">{movie.overview}</p> : null}
      </div>
    </>
  );

  if (href) {
    return (
      <Link
        href={href}
        className="discover-card-hit"
        draggable={false}
        aria-label={`Open ${movie.title}`}
        onClick={(e) => {
          if (shouldBlockNav?.()) e.preventDefault();
        }}
      >
        {body}
      </Link>
    );
  }
  return <div className="discover-card-hit">{body}</div>;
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
      <div className="discover-intro-copy">
        <h1>What are we watching?</h1>
        <p>Pick genres. Swipe right to save, left to skip.</p>
      </div>
      <div className="segmented discover-intro-seg">
        <button type="button" className={!series ? "active" : undefined} onClick={() => onSeries(false)}>
          Movies
        </button>
        <button type="button" className={series ? "active" : undefined} onClick={() => onSeries(true)}>
          Series
        </button>
      </div>
      <div className="discover-genre-cloud">
        {genres.map((g) => {
          const on = selected.includes(g.id);
          return (
            <button
              key={g.id}
              type="button"
              className={`discover-genre-pill${on ? " is-on" : ""}`}
              onClick={() => onToggle(g.id)}
            >
              <span aria-hidden>{genreEmoji(g.id)}</span>
              <span>{g.name}</span>
            </button>
          );
        })}
      </div>
      <div className="discover-start">
        <button type="button" className="discover-cta" onClick={onStart}>
          {selected.length === 0 ? "Surprise me" : "Let’s go"}
        </button>
      </div>
    </div>
  );
}

function EmojiBurst({ burst }: { burst: Burst }) {
  const count = burst.symbols.length;
  return (
    <div className="discover-burst" aria-hidden>
      {burst.symbols.map((symbol, index) => {
        const t = burst.seed;
        const jitter = Math.sin(t * 17 + index * 3.1);
        const size = (burst.big ? 28 : 22) + Math.abs(jitter) * 12;
        let x = 0;
        let y = 0;
        let spin = index * 20;
        const delay = index * 0.02;
        switch (burst.style) {
          case "ring": {
            const angle = (index / Math.max(count, 1)) * Math.PI * 2 - Math.PI / 2 + t * 0.7;
            const radius = (burst.big ? 120 : 86) + (index % 3) * 18 + t * 14;
            x = Math.cos(angle) * radius;
            y = Math.sin(angle) * radius - 12;
            break;
          }
          case "scatter": {
            x = (Math.sin(t * 9 + index * 2.1) * 0.5 + 0.5) * 180 - 90 + (index % 2 === 0 ? 24 : -24);
            y = (Math.cos(t * 7 + index * 1.7) * 0.5 + 0.5) * 160 - 100;
            spin = index * -28 + t * 50;
            break;
          }
          case "rise": {
            const spread = index - (count - 1) / 2;
            x = spread * (burst.big ? 30 : 24) + Math.sin(t * 6 + index) * 12;
            y = -(burst.big ? 150 : 110) - (index % 3) * 20 - t * 24;
            break;
          }
          case "firework": {
            const angle = (index / Math.max(count, 1)) * Math.PI * 2 + t * 12.3 + index * 0.37;
            const dist = (burst.big ? 100 : 78) + Math.abs(jitter) * 70 + (index % 5) * 10;
            x = Math.cos(angle) * dist + ((index % 3) - 1) * 14;
            y = Math.sin(angle) * dist - 40 - (index % 4) * 10;
            spin = jitter * 90;
            break;
          }
        }
        return (
          <span
            key={`${burst.id}-${index}`}
            className="discover-burst-emoji"
            style={
              {
                "--bx": `${x}px`,
                "--by": `${y}px`,
                "--bspin": `${spin}deg`,
                "--bsize": `${size}px`,
                "--bdelay": `${delay}s`,
              } as React.CSSProperties
            }
          >
            {symbol}
          </span>
        );
      })}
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
