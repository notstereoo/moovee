"use client";

import { useRouter } from "next/navigation";
import { useState } from "react";
import { joinErrorText, roomRpc, usePolling, type JoinResult, type RoomInvite } from "@/lib/rooms";
import { toast } from "./Toast";
import "./rooms.css";

/** Приглашение в комнату: висит сверху на любой странице, пока не ответят. */
export function RoomInviteBanner() {
  const router = useRouter();
  const [invites, setInvites] = useState<RoomInvite[]>([]);
  const [busy, setBusy] = useState(false);

  usePolling(async () => setInvites((await roomRpc<RoomInvite[]>("my_room_invites")) ?? []), 6000);

  const invite = invites[0];
  if (!invite) return null;

  async function answer(accept: boolean) {
    setBusy(true);
    try {
      if (accept) {
        const result = await roomRpc<JoinResult>("accept_room_invite", { p_room: invite.room_id });
        if (result.room_id) router.push("/discover");
        else toast(joinErrorText(result.error));
      } else {
        await roomRpc("decline_room_invite", { p_room: invite.room_id });
      }
      setInvites((list) => list.filter((i) => i.room_id !== invite.room_id));
    } catch {
      toast("Could not reach the room. Check your connection.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="room-banner" role="alert">
      <strong>{invite.display_name || invite.username} invited you to a room</strong>
      <span className="room-note">Pick a movie together</span>
      <div>
        <button type="button" className="room-btn dim" disabled={busy} onClick={() => void answer(false)}>
          Decline
        </button>
        <button type="button" className="room-btn" disabled={busy} onClick={() => void answer(true)}>
          Join
        </button>
      </div>
    </div>
  );
}
