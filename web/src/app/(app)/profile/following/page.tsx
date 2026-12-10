import Link from "next/link";
import { redirect } from "next/navigation";
import { DEMO_MODE } from "@/lib/demo";
import { listFollowing } from "@/lib/social";
import { createClient } from "@/lib/supabase/server";

export default async function FollowingPage() {
  if (DEMO_MODE) redirect("/profile");
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login");
  const people = await listFollowing(supabase, user.id).catch(() => []);

  return (
    <div className="shell space-y-4 py-6">
      <Link href="/profile" className="text-sm font-semibold text-[var(--tint)]">
        ‹ Profile
      </Link>
      <h1 className="text-2xl font-bold">Following</h1>
      <ul className="space-y-2">
        {people.map((p) => (
          <li key={p.id}>
            <Link
              href={`/u/${p.username}`}
              className="flex items-center gap-3 rounded-[16px] border border-[var(--separator)] bg-[var(--bg-elevated)] px-4 py-3"
            >
              <div className="grid h-10 w-10 place-items-center rounded-full bg-[var(--bg-secondary)] text-sm font-bold">
                {(p.display_name || p.username).slice(0, 1).toUpperCase()}
              </div>
              <div>
                <p className="font-semibold">{p.display_name || p.username}</p>
                <p className="text-xs text-[var(--secondary)]">@{p.username}</p>
              </div>
            </Link>
          </li>
        ))}
        {people.length === 0 ? <li className="text-[var(--secondary)]">Not following anyone yet</li> : null}
      </ul>
    </div>
  );
}
