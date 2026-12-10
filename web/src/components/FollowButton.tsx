"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { createClient } from "@/lib/supabase/client";
import { followUser, unfollowUser } from "@/lib/social";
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
  const [pending, start] = useTransition();

  if (viewerId === targetId) return null;

  function toggle() {
    const next = !following;
    setFollowing(next);
    start(async () => {
      try {
        const supabase = createClient();
        if (next) await followUser(supabase, viewerId, targetId);
        else await unfollowUser(supabase, viewerId, targetId);
        router.refresh();
      } catch {
        setFollowing(!next);
        toast("Could not update follow");
      }
    });
  }

  void isFriend;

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
      {following ? "Following" : "Follow"}
    </button>
  );
}
