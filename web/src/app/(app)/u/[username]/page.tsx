import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import { DEMO_MODE, demoCollections, demoProfile } from "@/lib/demo";
import { createClient } from "@/lib/supabase/server";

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

  const supabase = await createClient();
  const { data: profile } = await supabase
    .from("profiles")
    .select("*")
    .eq("username", username.toLowerCase())
    .maybeSingle();
  if (!profile) notFound();

  const {
    data: { user },
  } = await supabase.auth.getUser();
  const canSee = !profile.is_private || user?.id === profile.id;

  const { data: collections } = canSee
    ? await supabase
        .from("collections")
        .select("*")
        .eq("owner_id", profile.id)
        .eq("is_public", true)
        .eq("is_watch_later", false)
        .eq("is_watched", false)
        .order("created_at", { ascending: false })
        .limit(12)
    : { data: [] };

  return (
    <div className="space-y-6">
      <section className="glass-panel rounded-[28px] p-6">
        <h1 className="font-[family-name:var(--font-display)] text-3xl tracking-tight">
          {profile.display_name || profile.username}
        </h1>
        <p className="text-[var(--muted)]">@{profile.username}</p>
        {profile.bio ? <p className="mt-3 text-[var(--muted)]">{profile.bio}</p> : null}
        {!canSee ? (
          <p className="mt-4 text-sm text-[var(--muted)]">This profile is private.</p>
        ) : null}
      </section>

      {canSee ? (
        <section className="space-y-3">
          <h2 className="font-[family-name:var(--font-display)] text-2xl">Collections</h2>
          <ul className="space-y-2">
            {(collections ?? demoCollections).map((c) => (
              <li key={c.id}>
                <Link
                  href={`/collections/${c.id}`}
                  className="glass-panel block rounded-2xl px-4 py-3 hover:text-[var(--accent)]"
                >
                  {c.title}
                </Link>
              </li>
            ))}
            {(collections ?? []).length === 0 ? (
              <li className="text-[var(--muted)]">No public collections.</li>
            ) : null}
          </ul>
        </section>
      ) : null}
    </div>
  );
}
