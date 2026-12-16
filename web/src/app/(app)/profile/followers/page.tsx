import { redirect } from "next/navigation";
import { FollowListPanel } from "@/components/FollowListPanel";
import { getAuthedClient } from "@/lib/auth";
import { DEMO_MODE } from "@/lib/demo";
import { listFollowers } from "@/lib/social";

export default async function FollowersPage() {
  if (DEMO_MODE) redirect("/profile");
  const { supabase, user } = await getAuthedClient();
  if (!user) redirect("/login");
  const people = await listFollowers(supabase, user.id).catch(() => []);

  return (
    <FollowListPanel
      title="Followers"
      backHref="/profile"
      users={people}
      basePath="/profile/followers"
    />
  );
}
