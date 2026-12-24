"use client";

/* Свайпы в комнате: те же карточки, что в обычном Discover. */
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { Heart, Layers, Play, Share2, Undo2, X } from "lucide-react";
import { effectiveFilter, emptyFilter, filterToDiscoverOpts, type DiscoverFilter } from "@/lib/discover";
import { appMediaId, posterUrl } from "@/lib/media";
import { roomMovieId, roomRpc, toRoomMovie, type RoomMovie, type RoomState } from "@/lib/rooms";
import { details, discover, titleCardFacts, titleExtras } from "@/lib/tmdb";
import type { Movie } from "@/lib/types";
import { DiscoverCard } from "./DiscoverDeck";
import { SaveToCollection } from "./SaveToCollection";
import { toast } from "./Toast";
import { TrailerModal } from "./TrailerModal";

/** Семейное и мультфильмы — только если их выбрали (как `DiscoverFilter.forRoom` на iOS). */
const OPT_IN_GENRES = [16, 10751, 10762];

type RoomFilter = DiscoverFilter & { excludedGenres?: number[] | null };

function forRoom(filter: DiscoverFilter): RoomFilter {
  const out: RoomFilter = effectiveFilter(filter, null);
  out.excludedGenres = filter.genres.some((g) => OPT_IN_GENRES.includes(g)) ? null : OPT_IN_GENRES;
  return out;
}

async function deckPage(filter: RoomFilter, page: number) {
  const opts = filterToDiscoverOpts({ ...emptyFilter(filter.series), ...filter });
  const result = await discover({ ...opts, page } as Parameters<typeof discover>[0]);
  const excluded = new Set(filter.excludedGenres ?? []);
  const movies = result.results
    .filter((m) => m.posterPath && !(m.genres ?? []).some((g) => excluded.has(g.id)))
    .map(toRoomMovie);
  return { movies, totalPages: result.totalPages };
}

/** «Start» в режиме общей ленты: первая страница по фильтрам из настроек. `false` — ничего не нашлось. */
export async function startRoomSwipe(roomId: string, settings: unknown): Promise<boolean> {
  const chosen = forRoom({ ...emptyFilter(false), ...((settings ?? {}) as Partial<DiscoverFilter>) });
  // Начинаем не всегда с первой страницы, чтобы ленты не повторялись.
  let page = 1 + Math.floor(Math.random() * 3);
  let { movies } = await deckPage(chosen, page);
  if (!movies.length && page > 1) {
    page = 1;
    ({ movies } = await deckPage(chosen, page));
  }
  if (!movies.length) return false;
  await roomRpc("start_room_swipe", { p_room: roomId, p_filter: chosen, p_page: page, p_movies: movies });
  return true;
}

type Card = { movie: Movie; facts?: Awaited<ReturnType<typeof titleCardFacts>>; trailer?: string | null };

export function RoomSwipeScreen({
  room,
  refresh,
  vote,
  exit,
}: {
  room: RoomState;
  refresh: () => Promise<void>;
  vote: (roomId: string, movie: RoomMovie, liked: boolean, onFail: () => void) => void;
  /** Крестик с вариантами выхода. */
  exit: React.ReactNode;
}) {
  const router = useRouter();
  const [cards, setCards] = useState<Record<number, Card>>({});
  const [dx, setDx] = useState(0);
  const [dragging, setDragging] = useState(false);
  const [last, setLast] = useState<RoomMovie | null>(null);
  const [exhausted, setExhausted] = useState(false);
  const [confirmFinish, setConfirmFinish] = useState(false);
  const [saving, setSaving] = useState<Movie | null>(null);
  const [trailer, setTrailer] = useState<string | null>(null);
  const [retry, setRetry] = useState(0);
  const origin = useRef<number | null>(null);
  const moved = useRef(false);
  const requested = useRef(new Set<number>());

  const front = room.deck[0];
  const card = (m: RoomMovie): Card =>
    cards[roomMovieId(m)] ?? {
      movie: {
        id: roomMovieId(m),
        title: m.title,
        overview: null,
        posterPath: m.poster_path,
        backdropPath: null,
        releaseDate: m.year,
        voteAverage: null,
        runtime: null,
        genres: null,
      },
    };

  // Описание, оценку и трейлер ближайших карточек догружаем из каталога.
  const upcoming = room.deck.slice(0, 3).map(roomMovieId).join(",");
  useEffect(() => {
    for (const id of upcoming.split(",").filter(Boolean).map(Number)) {
      if (requested.current.has(id)) continue;
      requested.current.add(id);
      void Promise.all([details(id), titleCardFacts(id).catch(() => undefined), titleExtras(id).catch(() => null)])
        .then(([movie, facts, extras]) => {
          setCards((all) => ({ ...all, [id]: { movie: { ...movie, id }, facts, trailer: extras?.trailer?.key } }));
        })
        .catch(() => requested.current.delete(id));
    }
  }, [upcoming]);

  // Пока карточек мало, достраиваем общую ленту.
  const low =
    room.status === "swiping" &&
    room.deck.length < 10 &&
    // Раунд с лимитом: дальше него лента не нужна.
    (!room.card_limit || (room.deck_size ?? 0) < room.card_limit);
  useEffect(() => {
    const page = room.next_page;
    const filter = room.filter as RoomFilter | null;
    if (!low || exhausted || !page || !filter) return;
    let cancelled = false;
    let timer: number | undefined;
    void (async () => {
      try {
        const next = await deckPage(filter, page);
        if (cancelled) return;
        if (page > next.totalPages) return setExhausted(true);
        await roomRpc("extend_room_deck", { p_room: room.id, p_page: page, p_movies: next.movies });
        await refresh();
      } catch {
        if (!cancelled) timer = window.setTimeout(() => setRetry((n) => n + 1), 3000);
      }
    })();
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
    // room.filter меняется ссылкой на каждом опросе, поэтому в зависимостях только номер страницы.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [low, exhausted, room.next_page, room.id, retry, refresh]);

  function choose(liked: boolean) {
    setDx(0);
    if (!front) return;
    setLast(front);
    vote(room.id, front, liked, () => toast("Your vote wasn’t sent. Swipe again."));
  }

  const chooseRef = useRef(choose);
  useEffect(() => {
    chooseRef.current = choose;
  });
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.repeat) return;
      if (e.key === "ArrowRight") chooseRef.current(true);
      if (e.key === "ArrowLeft") chooseRef.current(false);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  async function undo() {
    if (!last) return;
    setLast(null);
    try {
      await roomRpc("unvote_room", { p_room: room.id, p_type: last.media_type, p_id: last.tmdb_id });
      // Убрать из списка уже свайпнутых, иначе карточка не вернётся.
      window.dispatchEvent(new CustomEvent("room-unvote", { detail: appMediaId(last.media_type, last.tmdb_id) }));
      await refresh();
    } catch {
      toast("Could not reach the room. Check your connection.");
    }
  }

  async function finish() {
    setConfirmFinish(false);
    try {
      await roomRpc("finish_swiping", { p_room: room.id });
      await refresh();
    } catch {
      toast("Could not reach the room. Check your connection.");
    }
  }

  async function share() {
    if (!front) return;
    const url = `${window.location.origin}/title/${roomMovieId(front)}`;
    try {
      if (navigator.share) await navigator.share({ title: front.title, url });
      else {
        await navigator.clipboard.writeText(url);
        toast("Link copied");
      }
    } catch {
      /* закрыли окно «Поделиться» */
    }
  }

  const current = front ? card(front) : null;
  const glow = Math.min(1, Math.abs(dx) / 100);

  return (
    <div className="discover-screen is-swiping room-screen">
      <div className="discover-backdrop" aria-hidden>
        {front?.poster_path ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={posterUrl(front.poster_path, "w342")!} alt="" className="discover-bg is-on" />
        ) : null}
        <div className="discover-veil" />
      </div>

      <div className="discover-top">
        {exit}
        {/* Подтверждение раскрывается из самой кнопки; передумал — нажми мимо. */}
        <div className="room-exit">
          <button type="button" className="room-finish" aria-expanded={confirmFinish} onClick={() => setConfirmFinish(true)}>
            Finish
          </button>
          {confirmFinish ? (
            <>
              <button
                type="button"
                className="room-exit-scrim"
                aria-label="Close menu"
                onClick={() => setConfirmFinish(false)}
              />
              <div className="room-exit-menu" role="menu">
                <span className="room-note">You won’t be able to swipe more.</span>
                <button type="button" role="menuitem" onClick={() => void finish()}>
                  I’m done
                </button>
              </div>
            </>
          ) : null}
        </div>
      </div>

      <div className="discover-scene">
        <div className="discover-scene-main">
      {current ? (
        <div className="discover-deck">
          <div className="discover-deck-stage">
            {room.deck.slice(0, 2).map((m, index) => {
              const isFront = index === 0;
              const item = card(m);
              return (
                <div
                  key={roomMovieId(m)}
                  className={`discover-slide${
                    isFront
                      ? ` is-front gesture-${dragging ? "dragging" : "idle"}${dx > 8 ? " tint-save" : dx < -8 ? " tint-skip" : ""}`
                      : " is-back"
                  }`}
                  style={
                    isFront
                      ? ({
                          "--drag-x": `${dx}px`,
                          "--drag-rot": `${dx / 28}deg`,
                          "--tint-opacity": dx ? String(0.1 + 0.22 * glow) : "0",
                        } as React.CSSProperties)
                      : undefined
                  }
                  aria-hidden={!isFront}
                  aria-label={isFront ? `Open ${m.title}` : undefined}
                  role={isFront ? "link" : undefined}
                  onPointerDown={
                    isFront
                      ? (e) => {
                          origin.current = e.clientX;
                          moved.current = false;
                          setDragging(true);
                          e.currentTarget.setPointerCapture(e.pointerId);
                        }
                      : undefined
                  }
                  onPointerMove={(e) => {
                    if (origin.current === null) return;
                    const next = e.clientX - origin.current;
                    if (Math.abs(next) > 8) moved.current = true;
                    setDx(next);
                  }}
                  onPointerUp={() => {
                    origin.current = null;
                    setDragging(false);
                    if (Math.abs(dx) > 100) choose(dx > 0);
                    else setDx(0);
                  }}
                  onPointerCancel={() => {
                    origin.current = null;
                    setDragging(false);
                    setDx(0);
                  }}
                  onClick={
                    isFront
                      ? () => {
                          if (!moved.current) router.push(`/title/${roomMovieId(m)}`);
                        }
                      : undefined
                  }
                >
                  <DiscoverCard movie={item.movie} facts={item.facts} />
                </div>
              );
            })}
          </div>

          <div className="discover-actions">
            <button
              type="button"
              className="glass-circle discover-act discover-act-lg text-[var(--red)]"
              aria-label="No"
              onClick={() => choose(false)}
            >
              <X size={22} strokeWidth={2.5} />
            </button>
            <button
              type="button"
              className="glass-circle discover-act"
              style={{ opacity: last ? 1 : 0.35 }}
              aria-label="Undo"
              disabled={!last}
              onClick={() => void undo()}
            >
              <Undo2 size={16} />
            </button>
            <button
              type="button"
              className="glass-circle discover-act"
              style={{ opacity: current.trailer ? 1 : 0.35 }}
              aria-label="Trailer"
              disabled={!current.trailer}
              onClick={() => setTrailer(current.trailer ?? null)}
            >
              <Play size={16} />
            </button>
            <button
              type="button"
              className="glass-circle discover-act"
              aria-label="Save to collection"
              onClick={() => setSaving(current.movie)}
            >
              <Layers size={16} />
            </button>
            <button type="button" className="glass-circle discover-act" aria-label="Share" onClick={() => void share()}>
              <Share2 size={16} />
            </button>
            <button
              type="button"
              className="glass-circle discover-act discover-act-lg text-[var(--green)]"
              aria-label="Yes"
              onClick={() => choose(true)}
            >
              <Heart size={20} fill="currentColor" />
            </button>
          </div>
        </div>
      ) : (
        <div className="discover-center">
          {exhausted ? (
            <>
              <p className="discover-msg-title">That’s all</p>
              <p className="discover-msg-text">No more movies for these filters. Tap Finish to see the results.</p>
            </>
          ) : (
            <div className="discover-spinner" />
          )}
        </div>
      )}

        </div>
      </div>

      {saving ? (
        <SaveToCollection movie={saving} variant="controlled" open onOpenChange={(open) => !open && setSaving(null)} />
      ) : null}
      {trailer ? <TrailerModal videoKey={trailer} onClose={() => setTrailer(null)} /> : null}
    </div>
  );
}
