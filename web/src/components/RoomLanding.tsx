"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { joinErrorText, roomRpc, type JoinResult } from "@/lib/rooms";
import { createClient } from "@/lib/supabase/client";
import "./rooms.css";

export function RoomLanding({ code }: { code: string }) {
  const router = useRouter();
  const [signedIn, setSignedIn] = useState<boolean | null>(null);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    createClient()
      .auth.getSession()
      .then(({ data }) => setSignedIn(Boolean(data.session)))
      .catch(() => setSignedIn(false));
  }, []);

  async function join() {
    setBusy(true);
    setError("");
    try {
      const result = await roomRpc<JoinResult>("join_room", { p_code: code });
      if (result.room_id) return router.replace("/discover");
      setError(joinErrorText(result.error));
    } catch {
      setError("Could not reach the room. Check your connection.");
    }
    setBusy(false);
  }

  return (
    <main className="room-landing">
      <span className="room-emoji" aria-hidden>
        🍿
      </span>
      <h1>You’re invited to pick a movie</h1>
      <p className="room-note">Room code</p>
      <span className="room-code">{code}</span>
      {signedIn ? (
        <button type="button" className="room-btn wide" disabled={busy} onClick={() => void join()}>
          Join here
        </button>
      ) : signedIn === false ? (
        <Link className="room-btn wide" href={`/login?next=${encodeURIComponent(`/room/${code}`)}`}>
          Log in to join
        </Link>
      ) : null}
      <a className="room-btn wide dim" href={`novistar://room/${code}`}>
        Open in the app
      </a>
      {error ? (
        <p className="room-error" role="alert">
          {error}
        </p>
      ) : null}
    </main>
  );
}
