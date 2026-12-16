import { notFound, redirect } from "next/navigation";
import { FollowListPanel } from "@/components/FollowListPanel";
import { getAuthedClient } from "@/lib/auth";
import { DEMO_MODE } from "@/lib/demo";
import { listFollowing } from "@/lib/social";
import type { Profile } from "@/lib/types";

export default async function PublicFollowingPage({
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
  if (user?.id === profile.id) redirect("/profile/following");

  const people = await listFollowing(supabase, profile.id).catch(() => []);

  return (
    <FollowListPanel
      title="Following"
      backHref={`/u/${profile.username}`}
      backLabel={profile.display_name || profile.username}
      users={people}
      basePath={`/u/${profile.username}/following`}
    />
  );
}
