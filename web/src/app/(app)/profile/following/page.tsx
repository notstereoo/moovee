import { redirect } from "next/navigation";
import { FollowListPanel } from "@/components/FollowListPanel";
import { getAuthedClient } from "@/lib/auth";
import { DEMO_MODE } from "@/lib/demo";
import { listFollowedPeople } from "@/lib/favorites";
import { listFollowing } from "@/lib/social";

export default async function FollowingPage({
  searchParams,
}: {
  searchParams: Promise<{ group?: string }>;
}) {
  if (DEMO_MODE) redirect("/profile");
  const params = await searchParams;
  const group =
    params.group === "actors" || params.group === "directors" ? params.group : "users";

  const { supabase, user } = await getAuthedClient();
  if (!user) redirect("/login");

  const [people, followed] = await Promise.all([
    listFollowing(supabase, user.id).catch(() => []),
    listFollowedPeople(supabase, user.id).catch(() => []),
  ]);

  const actors = followed.filter((p) => (p.department ?? "Acting") !== "Directing");
  const directors = followed.filter((p) => p.department === "Directing");

  return (
    <FollowListPanel
      title="Following"
      backHref="/profile"
      users={people}
      actors={actors}
      directors={directors}
      showPeopleGroups
      group={group}
      basePath="/profile/following"
    />
  );
}
