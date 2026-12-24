"use client";

/**
 * Комнаты: совместный выбор фильма. Правила и этапы — на сервере (`supabase/migrations/0014_rooms.sql`, `0015_room_swipe.sql`),
 * клиент опрашивает `room_state` раз в пару секунд. То же самое делает iOS (`RoomCenter.swift`).
 */
import { useCallback, useEffect, useRef, useState } from "react";
import { DEMO_MODE } from "./demo";
import { appMediaId, yearOf } from "./media";
import { createClient } from "./supabase/client";
import type { MediaType, Movie } from "./types";

export const ROOM_MAX_MEMBERS = 10;
export const ROOM_MAX_PICKS = 50;

export type RoomMovie = {
  media_type: MediaType;
  tmdb_id: number;
  title: string;
  year: string | null;
  poster_path: string | null;
  /** Кто «за» (только в итогах). */
  supporters?: string[];
};

export type RoomMember = {
  id: string;
  username: string;
  display_name: string;
  avatar_path: string | null;
  ready: boolean;
  left: boolean;
  /** Нажал «Finish». */
  done?: boolean;
  /** Сколько карточек пролистал. */
  swiped?: number;
  remaining: number;
};

export type RoomState = {
  id: string;
  code: string;
  status: "lobby" | "picking" | "voting" | "swiping" | "finished";
  /** Подборки участников или общая лента по фильтрам; null — создатель ещё выбирает. */
  mode?: "collections" | "discover" | null;
  /** Фильтр общей ленты и следующая страница каталога. */
  filter?: unknown;
  next_page?: number | null;
  deck_size?: number;
  /** Настройки создателя. */
  settings_filter?: unknown;
  card_limit?: number | null;
  guests_invite?: boolean;
  host_id: string;
  me: string;
  members: RoomMember[];
  my_picks: RoomMovie[];
  pool_count: number;
  deck_total: number;
  deck: RoomMovie[];
  results: RoomMovie[];
};

export type RoomFriend = {
  id: string;
  username: string;
  display_name: string;
  avatar_path: string | null;
  in_room: boolean;
  invited: boolean;
};

export type RoomInvite = {
  room_id: string;
  inviter_id: string;
  username: string;
  display_name: string;
  avatar_path: string | null;
};

export const roomMovieId = (m: RoomMovie) => appMediaId(m.media_type, m.tmdb_id);

export function toRoomMovie(movie: Movie): RoomMovie {
  return {
    media_type: movie.id < 0 ? "tv" : "movie",
    tmdb_id: Math.abs(movie.id),
    title: movie.title,
    year: yearOf(movie),
    poster_path: movie.posterPath,
  };
}

export async function roomRpc<T>(name: string, params?: Record<string, unknown>): Promise<T> {
  const { data, error } = await createClient().rpc(name, params);
  if (error) throw error;
  return data as T;
}

export function joinErrorText(error: string | undefined): string {
  if (error === "full") return "This room is full (10 people).";
  if (error === "started") return "This room has already started.";
  if (error === "too_many") return "Too many wrong codes. Try again in 10 minutes.";
  return "Room not found. Check the code.";
}

export type JoinResult = { room_id?: string; error?: string };

/** Повторяет `work`, пока компонент на экране и вкладка видима. */
export function usePolling(work: () => Promise<void>, ms: number) {
  const ref = useRef(work);
  useEffect(() => {
    ref.current = work;
  });
  useEffect(() => {
    if (DEMO_MODE) return;
    let stopped = false;
    let timer: number | undefined;
    const tick = async () => {
      if (!document.hidden) {
        // Нет сети или нет входа: пробуем в следующий раз.
        await ref.current().catch(() => {});
      }
      if (!stopped) timer = window.setTimeout(tick, ms);
    };
    void tick();
    return () => {
      stopped = true;
      window.clearTimeout(timer);
    };
  }, [ms]);
}

/** Комната, в которой я сейчас. `loading` — пока первый ответ не пришёл. */
export function useActiveRoom() {
  const [room, setRoom] = useState<RoomState | null>(null);
  const [loading, setLoading] = useState(!DEMO_MODE);
  // Растёт при выходе и входе: запоздавший ответ про прежнюю комнату отбрасывается.
  const generation = useRef(0);
  const voted = useRef(new Set<number>());
  const votes = useRef<Promise<void>>(Promise.resolve());

  const refresh = useCallback(async () => {
    const current = generation.current;
    try {
      const id = await roomRpc<string | null>("my_active_room");
      const state = id ? await roomRpc<RoomState | null>("room_state", { p_room: id }) : null;
      if (current !== generation.current) return;
      // Новый раунд: прошлые свайпы не должны прятать карточки.
      if (state?.status === "lobby") voted.current = new Set();
      if (state) state.deck = state.deck.filter((m) => !voted.current.has(roomMovieId(m)));
      setRoom(state);
    } finally {
      setLoading(false);
    }
  }, []);

  usePolling(refresh, 2000);

  // «Отменить»: карточку снова можно показывать.
  useEffect(() => {
    const onUnvote = (e: Event) => voted.current.delete((e as CustomEvent<number>).detail);
    window.addEventListener("room-unvote", onUnvote);
    return () => window.removeEventListener("room-unvote", onUnvote);
  }, []);

  /** Заново после создания, входа или выхода. */
  const reset = useCallback(async () => {
    generation.current += 1;
    voted.current = new Set();
    setRoom(null);
    await refresh().catch(() => {});
  }, [refresh]);

  /** Карточка уходит сразу, голоса отправляются по очереди. */
  const vote = useCallback(
    (roomId: string, movie: RoomMovie, liked: boolean, onFail: () => void) => {
      const key = roomMovieId(movie);
      voted.current.add(key);
      setRoom((r) => (r ? { ...r, deck: r.deck.filter((m) => roomMovieId(m) !== key) } : r));
      votes.current = votes.current.then(async () => {
        try {
          await roomRpc("vote_room", {
            p_room: roomId,
            p_type: movie.media_type,
            p_id: movie.tmdb_id,
            p_liked: liked,
          });
        } catch {
          voted.current.delete(key);
          onFail();
        }
        await refresh().catch(() => {});
      });
    },
    [refresh],
  );

  return { room, loading, refresh, reset, vote };
}
