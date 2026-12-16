import { ProfileView } from "@/components/ProfileView";
import { getAuthedClient } from "@/lib/auth";
import { totalLikesForUser } from "@/lib/engagement";
import { collectionCardStats, listMyCollections } from "@/lib/collections";
import { DEMO_MODE, demoCollections, demoItems, demoMovies, demoProfile } from "@/lib/demo";
import { listAllFavoriteTitles, listFavoritePeople } from "@/lib/favorites";
import { listUserReviews } from "@/lib/reviews";
import { profileSavesCount } from "@/lib/social";
import type { Collection, Profile } from "@/lib/types";

export default async function ProfilePage({
  searchParams,
}: {
  searchParams: Promise<{ edit?: string }>;
}) {
  const params = await searchParams;
  let profile: Profile = demoProfile;
  let viewerId: string | null = DEMO_MODE ? demoProfile.id : null;
  let followers = 12;
  let following = 8;
  let saves = 18;
  let collections = demoCollections.filter((c) => !c.is_watch_later && !c.is_watched);
  let favPosters = demoMovies.slice(0, 5).map((m) => m.posterPath);
  let peopleCount = 2;
  let likes = 6;
  let reviews: Awaited<ReturnType<typeof listUserReviews>> = [];
  let postersById: Record<string, (string | null)[]> = Object.fromEntries(
    demoCollections.map((c) => [
      c.id,
      (demoItems[c.id] ?? []).map((x) => x.media?.poster_path ?? null),
    ]),
  );
  let countsById: Record<string, number> = Object.fromEntries(
    demoCollections.map((c) => [c.id, (demoItems[c.id] ?? []).length]),
  );
  let savesById: Record<string, number> = Object.fromEntries(
    demoCollections.map((c) => [c.id, 3]),
  );

  if (!DEMO_MODE) {
    const { supabase, user } = await getAuthedClient();
    if (!user) return null;
    viewerId = user.id;

    const { data: row } = await supabase.from("profiles").select("*").eq("id", user.id).single();
    if (row) profile = row as Profile;

    const [all, f1, f2, saveCount, favs, actors, directors, likeCount, userReviews] =
      await Promise.all([
        listMyCollections(supabase, user.id),
        supabase.from("follows").select("*", { count: "exact", head: true }).eq("followee_id", user.id),
        supabase.from("follows").select("*", { count: "exact", head: true }).eq("follower_id", user.id),
        profileSavesCount(supabase, user.id).catch(() => 0),
        listAllFavoriteTitles(supabase, user.id).catch(() => []),
        listFavoritePeople(supabase, user.id, "actors").catch(() => []),
        listFavoritePeople(supabase, user.id, "directors").catch(() => []),
        totalLikesForUser(supabase, user.id).catch(() => 0),
        listUserReviews(supabase, user.id, 8).catch(() => []),
      ]);

    collections = (all as Collection[]).filter((c) => !c.is_watch_later && !c.is_watched);
    followers = f1.count ?? 0;
    following = f2.count ?? 0;
    saves = saveCount;
    likes = likeCount;
    reviews = userReviews;
    favPosters = favs.map((f) => f.media?.poster_path ?? null).filter(Boolean);
    peopleCount = actors.length + directors.length;


    const stats = await collectionCardStats(supabase, collections.slice(0, 24));
    postersById = Object.fromEntries(
      Object.entries(stats).map(([id, s]) => [id, s.posters]),
    );
    countsById = Object.fromEntries(
      Object.entries(stats).map(([id, s]) => [id, s.count]),
    );
    savesById = Object.fromEntries(
      Object.entries(stats).map(([id, s]) => [id, s.saves]),
    );
  }

  return (
    <ProfileView
      profile={profile}
      isMe
      viewerId={viewerId}
      followers={followers}
      following={following}
      saves={saves}
      sectionBasePath="/profile"
      collections={collections}
      favPosters={favPosters}
      peopleCount={peopleCount}
      likes={likes}
      openEditor={params.edit === "1"}
      postersById={postersById}
      countsById={countsById}
      savesById={savesById}
      reviews={reviews}
    />
  );
}
