"use client";

import { FormEvent, useState } from "react";
import { Hash, MoreHorizontal, Users } from "lucide-react";
import { DEMO_MODE } from "@/lib/demo";
import { joinErrorText, roomRpc, useActiveRoom, type JoinResult } from "@/lib/rooms";
import { DiscoverDeck } from "./DiscoverDeck";
import { RoomView } from "./RoomView";
import { toast } from "./Toast";
import "./rooms.css";

/** Вкладка Discover: своя колода, а если я в комнате — комната. */
export function DiscoverHome() {
  const { room, loading, refresh, reset, vote } = useActiveRoom();
  const [menu, setMenu] = useState(false);
  const [joining, setJoining] = useState(false);
  const [code, setCode] = useState("");
  const [busy, setBusy] = useState(false);

  if (room) return <RoomView room={room} refresh={refresh} reset={reset} vote={vote} />;

  async function run(work: () => Promise<void>) {
    setBusy(true);
    try {
      await work();
    } catch {
      toast("Could not reach the room. Check your connection.");
    } finally {
      setBusy(false);
    }
  }

  const create = () => {
    setMenu(false);
    void run(async () => {
      await roomRpc("create_room");
      await reset();
    });
  };

  const join = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      const result = await roomRpc<JoinResult>("join_room", { p_code: code });
      if (!result.room_id) return toast(joinErrorText(result.error));
      setJoining(false);
      setCode("");
      await reset();
    });
  };

  return (
    <>
      <DiscoverDeck />
      {!DEMO_MODE && !loading ? (
        <div className="room-menu">
          <button
            type="button"
            className="room-round"
            aria-label="Rooms"
            aria-expanded={menu}
            disabled={busy}
            onClick={() => setMenu((v) => !v)}
          >
            <MoreHorizontal size={22} />
          </button>
          {menu ? (
            <div className="room-menu-list" role="menu">
              <button type="button" role="menuitem" onClick={create}>
                <Users size={18} /> Create a Room
              </button>
              <button
                type="button"
                role="menuitem"
                onClick={() => {
                  setMenu(false);
                  setJoining(true);
                }}
              >
                <Hash size={18} /> Join a Room
              </button>
            </div>
          ) : null}
        </div>
      ) : null}
      {joining ? (
        <div className="room-modal" onClick={() => setJoining(false)}>
          <form onSubmit={join} onClick={(e) => e.stopPropagation()}>
            <h2>Join a Room</h2>
            <p className="room-note">Enter the 6-digit code</p>
            <input
              className="room-input code"
              autoFocus
              inputMode="numeric"
              autoComplete="off"
              placeholder="000000"
              aria-label="Room code"
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/\D/g, "").slice(0, 6))}
            />
            <button type="submit" className="room-btn wide" disabled={busy || code.length !== 6}>
              Join
            </button>
          </form>
        </div>
      ) : null}
    </>
  );
}
