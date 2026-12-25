"use client";

/* eslint-disable @next/next/no-img-element */
import Link from "next/link";
import { useEffect, useMemo, useRef, useState } from "react";
import { Check, Crown, Plus, Settings, X } from "lucide-react";
import { listMyCollections } from "@/lib/collections";
import { appMediaId, avatarPublicUrl, posterUrl } from "@/lib/media";
import {
  ROOM_MAX_MEMBERS,
  ROOM_MAX_PICKS,
  roomMovieId,
  roomRpc,
  toRoomMovie,
  type RoomFriend,
  type RoomMember,
  type RoomMovie,
  type RoomState,
} from "@/lib/rooms";
import {
  emptyFilter,
  formatCertification,
  genreEmoji,
  genresFor,
  LANGUAGES,
  yearBounds,
  type DiscoverFilter,
} from "@/lib/discover";
import { createClient } from "@/lib/supabase/client";
import { search } from "@/lib/tmdb";
import type { Collection } from "@/lib/types";
import { DiscoverTunePanel } from "./DiscoverTunePanel";
import { RoomBackdrop } from "./RoomBackdrop";
import { RoomSwipeScreen, startRoomSwipe } from "./RoomSwipe";
import { toast } from "./Toast";
import "./rooms.css";

type Props = {
  room: RoomState;
  refresh: () => Promise<void>;
  reset: () => Promise<void>;
  vote: (roomId: string, movie: RoomMovie, liked: boolean, onFail: () => void) => void;
};

const present = (room: RoomState) => room.members.filter((m) => !m.left);
const nameOf = (m: { display_name: string; username: string }) => m.display_name || m.username;
const failed = () => toast("Could not reach the room. Check your connection.");

export function RoomView({ room, refresh, reset, vote }: Props) {
  const [busy, setBusy] = useState(false);
  const [confirmExit, setConfirmExit] = useState(false);
  const [settings, setSettings] = useState(false);
  // Подборки создателя из настроек: добавятся сами после «Start».
  const [hostCollections, setHostCollections] = useState<string[]>([]);
  const hostPicks = useRef<RoomMovie[]>([]);
  const isHost = room.host_id === room.me;

  async function act(name: string, params: Record<string, unknown>, after = refresh) {
    setBusy(true);
    try {
      await roomRpc(name, params);
      await after();
    } catch {
      failed();
    } finally {
      setBusy(false);
    }
  }

  const advance = () => void act("advance_room", { p_room: room.id });
  const leave = () => void act("leave_room", { p_room: room.id }, reset);
  const restart = () => void act("restart_room", { p_room: room.id });

  async function start() {
    setBusy(true);
    try {
      if (room.mode === "collections") {
        await roomRpc("advance_room", { p_room: room.id });
        if (hostPicks.current.length) {
          await roomRpc("set_room_picks", { p_room: room.id, p_movies: hostPicks.current.slice(0, ROOM_MAX_PICKS) });
        }
      } else if (!(await startRoomSwipe(room.id, room.settings_filter))) {
        toast("Nothing matches these filters. Try other ones.");
      }
      await refresh();
    } catch {
      failed();
    } finally {
      setBusy(false);
    }
  }

  // Крестик «раскрывается» в выбор: выйти, закрыть для всех или остаться.
  const exit = (className: string) => (
    <div className="room-exit">
      <button
        type="button"
        className={className}
        aria-label="Leave room"
        aria-expanded={confirmExit}
        onClick={() => setConfirmExit(true)}
      >
        <X size={20} />
      </button>
      {confirmExit ? (
        <>
          <button type="button" className="room-exit-scrim" aria-label="Close menu" onClick={() => setConfirmExit(false)} />
          <div className="room-exit-menu" role="menu">
            <button type="button" role="menuitem" disabled={busy} onClick={leave}>
              Leave room
            </button>
            {isHost ? (
              <button
                type="button"
                role="menuitem"
                disabled={busy}
                onClick={() => void act("close_room", { p_room: room.id }, reset)}
              >
                Close room for everyone
              </button>
            ) : null}
          </div>
        </>
      ) : null}
    </div>
  );
  const done = room.members.find((m) => m.id === room.me)?.done === true;
  const swiping =
    !done && (room.status === "swiping" || (room.status === "voting" && room.deck.length > 0));

  // Свайпы — во весь экран, как обычный Discover.
  if (swiping) {
    return <RoomSwipeScreen room={room} refresh={refresh} vote={vote} exit={exit("glass-circle")} />;
  }

  return (
    <div className="room">
      <RoomBackdrop
        genres={room.mode === "collections" ? [] : ((room.settings_filter as Partial<DiscoverFilter> | null)?.genres ?? [])}
      />
      <header className="room-head">
        {exit("room-round")}
        <div className="room-title">
          <strong>Room</strong>
          <span>{room.code}</span>
        </div>
        {room.status === "lobby" && isHost ? (
          <button type="button" className="room-round" aria-label="Room settings" onClick={() => setSettings(true)}>
            <Settings size={20} />
          </button>
        ) : (
          <span className="room-head-space" />
        )}
      </header>


      {/* Ключ по этапу: новый экран плавно проявляется. */}
      <div className="room-stage" key={room.status}>
        {room.status === "lobby" ? (
          <Lobby
            room={room}
            busy={busy}
            onStart={() => void start()}
            onShare={() => void share(room.code)}
            onSettings={() => setSettings(true)}
          />
        ) : room.status === "picking" ? (
          <Picking room={room} busy={busy} act={act} onStartVoting={advance} />
        ) : (
          <Standings room={room} busy={busy} onFinish={advance} onRestart={restart} />
        )}
      </div>

      {settings && room.status === "lobby" && isHost ? (
        <RoomSettings
          room={room}
          chosen={hostCollections}
          onClose={() => setSettings(false)}
          onSave={(params, ids, picks) => {
            setHostCollections(ids);
            hostPicks.current = picks;
            setSettings(false);
            void act("set_room_settings", { p_room: room.id, ...params });
          }}
        />
      ) : null}
    </div>
  );
}

type SettingsParams = {
  p_mode: "discover" | "collections";
  p_filter: DiscoverFilter;
  p_card_limit: number | null;
  p_guests_invite: boolean;
};

/** Настройки комнаты (только у создателя): что свайпаем, фильтры или подборки, правила раунда. */
function RoomSettings({
  room,
  chosen,
  onClose,
  onSave,
}: {
  room: RoomState;
  chosen: string[];
  onClose: () => void;
  onSave: (params: SettingsParams, collectionIds: string[], picks: RoomMovie[]) => void;
}) {
  const [mode, setMode] = useState<SettingsParams["p_mode"]>(room.mode ?? "discover");
  const [limit, setLimit] = useState<number | null>(room.card_limit ?? null);
  const [guests, setGuests] = useState(room.guests_invite !== false);
  const [ids, setIds] = useState(chosen);
  const [collections, setCollections] = useState<CollectionWithItems[]>([]);
  const [initial] = useState<DiscoverFilter>(() => ({
    ...emptyFilter(false),
    ...((room.settings_filter ?? {}) as Partial<DiscoverFilter>),
  }));

  useEffect(() => {
    loadMyCollections(room.me).then(setCollections).catch(() => {});
  }, [room.me]);

  function save(filter: DiscoverFilter) {
    const unique = new Map<number, RoomMovie>();
    for (const c of collections.filter((c) => ids.includes(c.id))) {
      for (const m of c.movies) unique.set(roomMovieId(m), m);
    }
    onSave({ p_mode: mode, p_filter: filter, p_card_limit: limit, p_guests_invite: guests }, ids, [...unique.values()]);
  }

  return (
    <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="Room settings">
      <button type="button" className="sheet-backdrop" aria-label="Close" onClick={onClose} />
      <div className="sheet-panel room-settings">
        <div className="sheet-head">
          <button type="button" className="sheet-link" onClick={onClose}>
            Cancel
          </button>
          <strong>Room settings</strong>
          <span className="sheet-link" style={{ visibility: "hidden" }}>
            Cancel
          </span>
        </div>

        <div className="room-tabs">
          <button type="button" aria-pressed={mode === "discover"} onClick={() => setMode("discover")}>
            New search
          </button>
          <button type="button" aria-pressed={mode === "collections"} onClick={() => setMode("collections")}>
            Collections
          </button>
        </div>

        <label className="room-rule">
          Guests can invite friends
          <input type="checkbox" checked={guests} onChange={(e) => setGuests(e.target.checked)} />
        </label>

        {mode === "discover" ? (
          <div className="room-stage" key="discover">
            <div className="room-rule">
              Cards per person
              <span className="room-limits">
                {[null, 20, 30, 50].map((n) => (
                  <button key={n ?? 0} type="button" aria-pressed={limit === n} onClick={() => setLimit(n)}>
                    {n ?? "∞"}
                  </button>
                ))}
              </span>
            </div>
            <DiscoverTunePanel filter={initial} embedded onApply={save} />
          </div>
        ) : (
          <div className="room-stage" key="collections">
            <p className="room-note">Choose your collections now. Others add theirs after Start.</p>
            {collections.length === 0 ? (
              <p className="room-note">No collections yet. You can add movies with search after Start.</p>
            ) : null}
            <ul className="room-list">
              {collections.map((c) => {
                const on = ids.includes(c.id);
                return (
                  <li key={c.id}>
                    <button
                      type="button"
                      className="room-row"
                      aria-pressed={on}
                      onClick={() => setIds((list) => (on ? list.filter((id) => id !== c.id) : [...list, c.id]))}
                    >
                      <Thumb path={c.cover_poster_path ?? c.movies[0]?.poster_path} />
                      <span className="room-row-text">
                        <strong>{c.title}</strong>
                        <span className="room-note">{c.movies.length === 1 ? "1 film" : `${c.movies.length} films`}</span>
                      </span>
                      {on ? <Check size={22} className="room-ok" /> : <span className="room-empty-check" />}
                    </button>
                  </li>
                );
              })}
            </ul>
            <button type="button" className="room-btn wide" onClick={() => save(initial)}>
              Save
            </button>
          </div>
        )}
      </div>
    </div>
  );
}

async function share(code: string) {
  const url = `${window.location.origin}/room/${code}`;
  const text = `Let’s pick a movie together on Novistar. Room code: ${code}`;
  try {
    if (navigator.share) await navigator.share({ text, url });
    else {
      await navigator.clipboard.writeText(`${text}\n${url}`);
      toast("Invite link copied");
    }
  } catch {
    /* пользователь закрыл окно «Поделиться» */
  }
}

function Avatar({ person, size = 44 }: { person: { display_name: string; username: string; avatar_path: string | null }; size?: number }) {
  const url = avatarPublicUrl(person.avatar_path);
  const style = { width: size, height: size, fontSize: size * 0.45 };
  return url ? (
    <img className="room-avatar" style={style} src={url} alt={nameOf(person)} title={nameOf(person)} />
  ) : (
    <span className="room-avatar" style={style} title={nameOf(person)}>
      {nameOf(person).slice(0, 1).toUpperCase()}
    </span>
  );
}

function Members({ room, note }: { room: RoomState; note?: (m: RoomMember) => { text: string; done: boolean } }) {
  return (
    <ul className="room-members">
      {present(room).map((m) => {
        const info = note?.(m);
        return (
          <li key={m.id}>
            <span className="room-member-face">
              <Avatar person={m} size={56} />
              {m.id === room.host_id ? <Crown size={14} className="room-crown" aria-label="Host" /> : null}
            </span>
            <span className="room-member-name">{m.id === room.me ? "You" : nameOf(m)}</span>
            {info ? <span className={info.done ? "room-note done" : "room-note"}>{info.text}</span> : null}
          </li>
        );
      })}
    </ul>
  );
}

/** Что выбрал создатель: видно всем в комнате и обновляется вслед за настройками. */
function ChoiceCard({ room, onEdit }: { room: RoomState; onEdit?: () => void }) {
  const filter = (room.settings_filter ?? {}) as Partial<DiscoverFilter>;
  const discover = room.mode !== "collections";
  const genres = genresFor(filter.series ?? false).filter((g) => filter.genres?.includes(g.id));
  const years = yearBounds();
  const lines: [string, string | null | false | undefined][] = [
    ["Type", filter.series ? "Series" : "Movies"],
    ["Genres", genres.length === 0 && "Any"],
    ["Release years", !!(filter.yearFrom || filter.yearTo) && `${filter.yearFrom ?? years.min} – ${filter.yearTo ?? years.max}`],
    ["Minimum rating", !!filter.minRating && `${Math.round(filter.minRating)}+`],
    [
      "Length",
      !!filter.maxRuntime &&
        (filter.maxRuntime === 90 ? "Under 90 min" : filter.maxRuntime === 120 ? "Under 2 hours" : "Under 3 hours"),
    ],
    ["Language", !!filter.language && (LANGUAGES.find((l) => l.code === filter.language)?.name ?? filter.language)],
    ["Age rating", !!filter.maxCertification && `Up to ${formatCertification(filter.maxCertification)}`],
    ["Actor", filter.withCastName],
    ["Cards per person", room.card_limit ? String(room.card_limit) : "∞"],
  ];

  return (
    <section className="room-choice">
      <div className="room-choice-head">
        <h2>{onEdit ? "Your choice" : "Host’s choice"}</h2>
        {onEdit ? (
          <button type="button" className="room-edit" onClick={onEdit}>
            ✎ Edit
          </button>
        ) : null}
      </div>
      <strong className="room-choice-source">{discover ? "✨ New search" : "🗂 Collections"}</strong>
      {discover ? (
        <>
          {genres.length ? (
            <div className="room-choice-genres">
              {genres.map((g) => (
                <span key={g.id}>
                  {genreEmoji(g.id)} {g.name}
                </span>
              ))}
            </div>
          ) : null}
          <dl>
            {lines.map(([title, value]) =>
              value ? (
                <div key={title}>
                  <dt>{title}</dt>
                  <dd>{value}</dd>
                </div>
              ) : null,
            )}
          </dl>
        </>
      ) : (
        <p className="room-note">Everyone adds movies from their own collections after Start.</p>
      )}
    </section>
  );
}

function Lobby({
  room,
  busy,
  onStart,
  onShare,
  onSettings,
}: {
  room: RoomState;
  busy: boolean;
  onStart: () => void;
  onShare: () => void;
  onSettings: () => void;
}) {
  const [friends, setFriends] = useState<RoomFriend[]>([]);
  const count = present(room).length;
  const isHost = room.host_id === room.me;
  const canInvite = isHost || room.guests_invite !== false;
  useEffect(() => {
    roomRpc<RoomFriend[]>("room_friends", { p_room: room.id }).then(setFriends).catch(() => {});
  }, [room.id, count]);

  async function invite(friend: RoomFriend) {
    setFriends((list) => list.map((f) => (f.id === friend.id ? { ...f, invited: true } : f)));
    try {
      await roomRpc("invite_to_room", { p_room: room.id, p_user: friend.id });
    } catch {
      failed();
    }
  }

  return (
    <>
      <div className="room-body">
        <div className="room-code-block">
          <span className="room-note">Room code</span>
          <span className="room-code">{room.code}</span>
          {canInvite ? (
            <button type="button" className="room-btn" onClick={onShare}>
              Share invite link
            </button>
          ) : null}
        </div>
        <div className="room-present">
          <h2>
            In the room · {count} of {ROOM_MAX_MEMBERS}
          </h2>
          <Members room={room} />
        </div>
        <ChoiceCard room={room} onEdit={isHost ? onSettings : undefined} />
        {canInvite ? (
          <>
        <h2>Invite friends</h2>
        {friends.length === 0 ? (
          <p className="room-note">
            Friends are people you follow who follow you back. Send them the link or the code.
          </p>
        ) : null}
        <ul className="room-list">
          {friends.map((f) => (
            <li key={f.id} className="room-row">
              <Avatar person={f} />
              <span className="room-row-text">
                <strong>{nameOf(f)}</strong>
                <span className="room-note">@{f.username}</span>
              </span>
              {f.in_room ? (
                <Check size={22} className="room-ok" aria-label="In the room" />
              ) : (
                <button type="button" className="room-btn small dim" disabled={f.invited} onClick={() => void invite(f)}>
                  {f.invited ? "Invited" : "Invite"}
                </button>
              )}
            </li>
          ))}
        </ul>
          </>
        ) : null}
      </div>
      <footer className="room-foot">
        {room.host_id === room.me ? (
          <button type="button" className="room-btn wide" disabled={busy || count < 2} onClick={onStart}>
            Start
          </button>
        ) : (
          <p className="room-note">Waiting for the host to start…</p>
        )}
      </footer>
    </>
  );
}

type CollectionWithItems = Collection & { movies: RoomMovie[] };

async function loadMyCollections(userId: string): Promise<CollectionWithItems[]> {
  const supabase = createClient();
  const all = (await listMyCollections(supabase, userId)).filter((c) => !c.is_watched);
  if (!all.length) return [];
  const { data, error } = await supabase
    .from("collection_items")
    .select("collection_id, media_type, tmdb_id, position, media(title, year, poster_path)")
    .in("collection_id", all.map((c) => c.id))
    .order("position", { ascending: true });
  if (error) throw error;
  type Row = {
    collection_id: string;
    media_type: RoomMovie["media_type"];
    tmdb_id: number;
    media: { title: string; year: string | null; poster_path: string | null } | null;
  };
  const rows = (data ?? []) as unknown as Row[];
  return all
    .map((c) => ({
      ...c,
      movies: rows
        .filter((r) => r.collection_id === c.id && r.media)
        .map((r) => ({ media_type: r.media_type, tmdb_id: r.tmdb_id, ...r.media! })),
    }))
    .filter((c) => c.movies.length > 0);
}

function Picking({
  room,
  busy,
  act,
  onStartVoting,
}: {
  room: RoomState;
  busy: boolean;
  act: (name: string, params: Record<string, unknown>) => Promise<void>;
  onStartVoting: () => void;
}) {
  const ready = room.members.find((m) => m.id === room.me)?.ready === true;
  const [editing, setEditing] = useState(false);
  const [query, setQuery] = useState("");
  const [found, setFound] = useState<RoomMovie[]>([]);
  const [collections, setCollections] = useState<CollectionWithItems[]>([]);
  const [chosen, setChosen] = useState<string[]>([]);
  const [extra, setExtra] = useState<RoomMovie[]>(room.my_picks);

  useEffect(() => {
    loadMyCollections(room.me).then(setCollections).catch(() => {});
  }, [room.me]);

  useEffect(() => {
    const text = query.trim();
    let cancelled = false;
    const timer = window.setTimeout(async () => {
      if (!text) return setFound([]);
      const pages = await Promise.allSettled([search(text, 1, false), search(text, 1, true)]);
      if (cancelled) return;
      setFound(pages.flatMap((p) => (p.status === "fulfilled" ? p.value.results.slice(0, 10) : [])).map(toRoomMovie));
    }, 300);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [query]);

  const picks = useMemo(() => {
    const unique = new Map<number, RoomMovie>();
    const fromCollections = collections.filter((c) => chosen.includes(c.id)).flatMap((c) => c.movies);
    for (const m of [...extra, ...fromCollections]) unique.set(roomMovieId(m), m);
    return [...unique.values()];
  }, [extra, collections, chosen]);

  if (ready && !editing) {
    const nobody = present(room).every((m) => m.ready) && room.pool_count === 0;
    return (
      <>
        <div className="room-body center">
          <span className="room-emoji" aria-hidden>
            🍿
          </span>
          <h2>{room.my_picks.length ? `You added ${room.my_picks.length}` : "You’re just voting"}</h2>
          <p className="room-note">
            {nobody ? "Nobody added a movie yet. Someone has to add at least one." : "Voting starts when everyone is ready."}
          </p>
          <Members room={room} note={(m) => ({ text: m.ready ? "Ready" : "Choosing", done: m.ready })} />
        </div>
        <footer className="room-foot">
          <button type="button" className="room-btn wide dim" onClick={() => setEditing(true)}>
            Change my movies
          </button>
          {room.host_id === room.me ? (
            <button type="button" className="room-btn wide" disabled={busy || room.pool_count === 0} onClick={onStartVoting}>
              Start voting now
            </button>
          ) : null}
        </footer>
      </>
    );
  }

  const isExtra = (m: RoomMovie) => extra.some((x) => roomMovieId(x) === roomMovieId(m));
  const toggle = (m: RoomMovie) =>
    setExtra((list) => (isExtra(m) ? list.filter((x) => roomMovieId(x) !== roomMovieId(m)) : [...list, m]));

  const movieRow = (m: RoomMovie) => (
    <li key={roomMovieId(m)}>
      <button type="button" className="room-row" aria-pressed={isExtra(m)} onClick={() => toggle(m)}>
        <Thumb path={m.poster_path} />
        <span className="room-row-text">
          <strong>{m.title}</strong>
          <span className="room-note">{m.year}</span>
        </span>
        {isExtra(m) ? <Check size={22} className="room-ok" /> : <Plus size={22} />}
      </button>
    </li>
  );

  async function submit() {
    await act("set_room_picks", { p_room: room.id, p_movies: picks.slice(0, ROOM_MAX_PICKS) });
    setEditing(false);
  }

  return (
    <>
      <div className="room-body">
        <input
          className="room-input"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          placeholder="Add a movie or series"
          aria-label="Add a movie or series"
        />
        {query ? (
          <ul className="room-list">{found.map(movieRow)}</ul>
        ) : (
          <>
            {extra.length ? (
              <>
                <h2>Added by search</h2>
                <ul className="room-list">{extra.map(movieRow)}</ul>
              </>
            ) : null}
            <h2>Your collections</h2>
            {collections.length === 0 ? (
              <p className="room-note">No collections yet. Add movies with the search above, or skip.</p>
            ) : null}
            <ul className="room-list">
              {collections.map((c) => {
                const on = chosen.includes(c.id);
                return (
                  <li key={c.id}>
                    <button
                      type="button"
                      className="room-row"
                      aria-pressed={on}
                      onClick={() => setChosen((list) => (on ? list.filter((id) => id !== c.id) : [...list, c.id]))}
                    >
                      <Thumb path={c.cover_poster_path ?? c.movies[0]?.poster_path} />
                      <span className="room-row-text">
                        <strong>{c.title}</strong>
                        <span className="room-note">{c.movies.length === 1 ? "1 film" : `${c.movies.length} films`}</span>
                      </span>
                      {on ? <Check size={22} className="room-ok" /> : <span className="room-empty-check" />}
                    </button>
                  </li>
                );
              })}
            </ul>
          </>
        )}
      </div>
      <footer className="room-foot">
        {picks.length > ROOM_MAX_PICKS ? (
          <p className="room-note">
            Up to {ROOM_MAX_PICKS} per person: only the first {ROOM_MAX_PICKS} will be added.
          </p>
        ) : null}
        <button
          type="button"
          className={`room-btn wide${picks.length ? "" : " dim"}`}
          disabled={busy}
          onClick={() => void submit()}
        >
          {picks.length ? `Add ${Math.min(picks.length, ROOM_MAX_PICKS)}` : "Skip — I’ll just vote"}
        </button>
      </footer>
    </>
  );
}

function Thumb({ path }: { path: string | null | undefined }) {
  const url = posterUrl(path, "w185");
  return url ? <img className="room-thumb" src={url} alt="" /> : <span className="room-thumb" />;
}

function Standings({
  room,
  busy,
  onFinish,
  onRestart,
}: {
  room: RoomState;
  busy: boolean;
  onFinish: () => void;
  onRestart: () => void;
}) {
  const finished = room.status === "finished";
  const voters = room.members.length;
  const unanimous = room.results.filter((m) => m.supporters?.length === voters).length;
  const winner = finished ? room.results.find((m) => m.supporters?.length) : undefined;
  const progress = (m: RoomMember) => {
    if (room.mode === "discover") {
      return { text: m.done ? `Done · ${m.swiped ?? 0}` : `${m.swiped ?? 0} swiped`, done: m.done === true };
    }
    const over = m.done === true || m.remaining === 0;
    return { text: over ? "Done" : `${m.remaining} left`, done: over };
  };

  const subtitle = !finished
    ? "Waiting for everyone to finish swiping…"
    : !winner
    ? "Nobody liked anything this time."
    : unanimous === 1
      ? "Everyone agreed!"
      : unanimous > 1
        ? `Everyone agreed on ${unanimous} movies`
        : "The most votes";

  const faces = (m: RoomMovie, size: number) => (
    <span className="room-faces">
      {room.members
        .filter((p) => m.supporters?.includes(p.id))
        .map((p) => (
          <Avatar key={p.id} person={p} size={size} />
        ))}
    </span>
  );

  return (
    <>
      <div className="room-body">
        <div className="room-results-head">
          <h1>{finished ? "Tonight’s pick" : "Live results"}</h1>
          <p className="room-note">{subtitle}</p>
        </div>
        {!finished ? (
          <Members room={room} note={progress} />
        ) : null}
        {winner ? (
          <Link className="room-winner" href={`/title/${roomMovieId(winner)}`}>
            {winner.poster_path ? <img src={posterUrl(winner.poster_path, "w500")!} alt="" /> : null}
            <strong>{winner.title}</strong>
            {faces(winner, 30)}
          </Link>
        ) : null}
        <ol className="room-list">
          {room.results.map((m, i) => (
            <li key={appMediaId(m.media_type, m.tmdb_id)}>
              <Link className="room-row" href={`/title/${roomMovieId(m)}`}>
                <span className="room-place">{i + 1}</span>
                <Thumb path={m.poster_path} />
                <span className="room-row-text">
                  <strong>{m.title}</strong>
                  {faces(m, 22)}
                </span>
                <span className="room-score">
                  <strong>
                    {m.supporters?.length ?? 0}/{voters}
                  </strong>
                  {m.supporters?.length === voters ? <span className="room-note done">Everyone</span> : null}
                </span>
              </Link>
            </li>
          ))}
        </ol>
      </div>
      <footer className="room-foot">
        {finished ? (
          room.host_id === room.me ? (
            <button type="button" className="room-btn wide" disabled={busy} onClick={onRestart}>
              New round
            </button>
          ) : (
            <p className="room-note">The host can start a new round</p>
          )
        ) : room.host_id === room.me ? (
          <button type="button" className="room-btn wide dim" disabled={busy} onClick={onFinish}>
            Finish for all
          </button>
        ) : null}
      </footer>
    </>
  );
}
