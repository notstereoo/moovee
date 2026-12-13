import { notFound, redirect } from "next/navigation";
import { ProfileView } from "@/components/ProfileView";
import { getAuthedClient } from "@/lib/auth";
import { totalLikesForUser } from "@/lib/engagement";
import { collectionCardStats } from "@/lib/collections";
import { DEMO_MODE, demoProfile } from "@/lib/demo";
import { listAllFavoriteTitles, listFavoritePeople } from "@/lib/favorites";
import {
  areFriends,
  followCounts,
  isFollowing,
  profileSavesCount,
} from "@/lib/social";
import type { Collection, Profile } from "@/lib/types";

export default async function PublicProfilePage({
  params,
}: {
  params: Promise<{ username: string }>;
}) {
  const { username } = await params;

  if (DEMO_MODE) {
    if (username.toLowerCase() !== demoProfile.username) notFound();
    redirect("/profile");
  }

  const { supabase, user } = await getAuthedClient();
  const { data: row } = await supabase
    .from("profiles")
    .select("*")
    .eq("username", username.toLowerCase())
    .maybeSingle();
  if (!row) notFound();
  const profile = row as Profile;

  if (user?.id === profile.id) redirect("/profile");

  const canSee = !profile.is_private || user?.id === profile.id;
  const [counts, saves, likes] = await Promise.all([
    followCounts(supabase, profile.id).catch(() => ({
      followers: 0,
      following: 0,
    })),
    profileSavesCount(supabase, profile.id).catch(() => 0),
    totalLikesForUser(supabase, profile.id).catch(() => 0),
  ]);

  let following = false;
  let friends = false;
  if (user) {
    following = await isFollowing(supabase, user.id, profile.id).catch(() => false);
    friends = await areFriends(supabase, user.id, profile.id).catch(() => false);
  }

  let collections: Collection[] = [];
  let favPosters: (string | null)[] = [];
  let peopleCount = 0;
  let postersById: Record<string, (string | null)[]> = {};
  let countsById: Record<string, number> = {};
  let savesById: Record<string, number> = {};

  if (canSee) {
    const [{ data: cols }, favs, actors, directors] = await Promise.all([
      supabase
        .from("collections")
        .select("*")
        .eq("owner_id", profile.id)
        .eq("is_public", true)
        .eq("is_watch_later", false)
        .eq("is_watched", false)
        .order("pin_position", { ascending: true })
        .order("created_at", { ascending: false })
        .limit(12),
      listAllFavoriteTitles(supabase, profile.id).catch(() => []),
      listFavoritePeople(supabase, profile.id, "actors").catch(() => []),
      listFavoritePeople(supabase, profile.id, "directors").catch(() => []),
    ]);
    collections = (cols ?? []) as Collection[];
    favPosters = favs.map((f) => f.media?.poster_path ?? null).filter(Boolean);
    peopleCount = actors.length + directors.length;

    const stats = await collectionCardStats(supabase, collections);
    postersById = Object.fromEntries(Object.entries(stats).map(([id, s]) => [id, s.posters]));
    countsById = Object.fromEntries(Object.entries(stats).map(([id, s]) => [id, s.count]));
    savesById = Object.fromEntries(Object.entries(stats).map(([id, s]) => [id, s.saves]));

    if (user) {
    }
  }

  return (
    <ProfileView
      profile={profile}
      isMe={false}
      viewerId={user?.id ?? null}
      followers={counts.followers}
      following={counts.following}
      saves={saves}
      likes={likes}
      isFollowing={following}
      isFriend={friends}
      canSeeContent={canSee}
      sectionBasePath={`/u/${profile.username}`}
      collections={collections}
      favPosters={favPosters}
      peopleCount={peopleCount}
      postersById={postersById}
      countsById={countsById}
      savesById={savesById}
    />
  );
}
