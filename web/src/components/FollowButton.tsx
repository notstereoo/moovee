"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { createClient } from "@/lib/supabase/client";
import { areFriends, followUser, unfollowUser } from "@/lib/social";
import { toast } from "./Toast";

export function FollowButton({
  viewerId,
  targetId,
  initiallyFollowing,
  isFriend = false,
}: {
  viewerId: string;
  targetId: string;
  initiallyFollowing: boolean;
  isFriend?: boolean;
}) {
  const router = useRouter();
  const [following, setFollowing] = useState(initiallyFollowing);
  const [friends, setFriends] = useState(isFriend);
  const [pending, start] = useTransition();

  if (viewerId === targetId) return null;

  function toggle() {
    const next = !following;
    setFollowing(next);
    if (!next) setFriends(false);
    start(async () => {
      try {
        const supabase = createClient();
        if (next) await followUser(supabase, viewerId, targetId);
        else await unfollowUser(supabase, viewerId, targetId);
        if (next) {
          const mutual = await areFriends(supabase, viewerId, targetId).catch(() => false);
          setFriends(mutual);
        }
        router.refresh();
      } catch {
        setFollowing(!next);
        setFriends(isFriend);
        toast("Could not update follow");
      }
    });
  }

  const label = following ? (friends ? "Friends" : "Following") : "Follow";

  return (
    <button
      type="button"
      disabled={pending}
      onClick={toggle}
      className={`rounded-[8px] px-3.5 py-2 text-[13px] font-bold transition ${
        following
          ? "bg-[var(--bg-secondary)] text-[var(--label)]"
          : "bg-[var(--pink)] text-white"
      }`}
    >
      {label}
    </button>
  );
}
