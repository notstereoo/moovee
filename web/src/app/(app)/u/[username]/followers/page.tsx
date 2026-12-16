import { notFound, redirect } from "next/navigation";
import { FollowListPanel } from "@/components/FollowListPanel";
import { getAuthedClient } from "@/lib/auth";
import { DEMO_MODE } from "@/lib/demo";
import { listFollowers } from "@/lib/social";
import type { Profile } from "@/lib/types";

export default async function PublicFollowersPage({
  params,
}: {
  params: Promise<{ username: string }>;
}) {
  if (DEMO_MODE) redirect("/profile");
  const { username } = await params;
  const { supabase, user } = await getAuthedClient();
  const { data: row } = await supabase
    .from("profiles")
    .select("*")
    .eq("username", username.toLowerCase())
    .maybeSingle();
  if (!row) notFound();
  const profile = row as Profile;
  if (user?.id === profile.id) redirect("/profile/followers");

  const people = await listFollowers(supabase, profile.id).catch(() => []);

  return (
    <FollowListPanel
      title="Followers"
      backHref={`/u/${profile.username}`}
      backLabel={profile.display_name || profile.username}
      users={people}
      basePath={`/u/${profile.username}/followers`}
    />
  );
}
