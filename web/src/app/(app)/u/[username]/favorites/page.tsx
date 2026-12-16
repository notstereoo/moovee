import Link from "next/link";
import { notFound, redirect } from "next/navigation";
import { getAuthedClient } from "@/lib/auth";
import { DEMO_MODE } from "@/lib/demo";
import { listAllFavoriteTitles, listFavoritePeople } from "@/lib/favorites";
import { appMediaId, posterUrl, profileUrl } from "@/lib/media";
import type { Profile } from "@/lib/types";

export default async function PublicFavoritesPage({
  params,
  searchParams,
}: {
  params: Promise<{ username: string }>;
  searchParams: Promise<{ tab?: string }>;
}) {
  if (DEMO_MODE) redirect("/favorites");
  const { username } = await params;
  const q = await searchParams;
  const tab = q.tab === "people" ? "people" : "titles";

  const { supabase, user } = await getAuthedClient();
  const { data: row } = await supabase
    .from("profiles")
    .select("*")
    .eq("username", username.toLowerCase())
    .maybeSingle();
  if (!row) notFound();
  const profile = row as Profile;
  if (user?.id === profile.id) redirect("/favorites");

  const canSee = !profile.is_private || user?.id === profile.id;
  if (!canSee) {
    return (
      <div className="shell space-y-4 py-6">
        <Link href={`/u/${profile.username}`} className="text-sm font-semibold text-[var(--tint)]">
          ‹ @{profile.username}
        </Link>
        <h1 className="text-2xl font-bold">Favorites</h1>
        <p className="text-[var(--secondary)]">This profile is private.</p>
      </div>
    );
  }

  const [titles, actors, directors] = await Promise.all([
    listAllFavoriteTitles(supabase, profile.id).catch(() => []),
    listFavoritePeople(supabase, profile.id, "actors").catch(() => []),
    listFavoritePeople(supabase, profile.id, "directors").catch(() => []),
  ]);
  const people = [...actors, ...directors];

  return (
    <div className="shell space-y-5 py-6 pb-16">
      <Link href={`/u/${profile.username}`} className="text-sm font-semibold text-[var(--tint)]">
        ‹ @{profile.username}
      </Link>
      <h1 className="text-2xl font-bold">Favorites</h1>
      <div className="segmented max-w-sm">
        <Link
          href={`/u/${profile.username}/favorites`}
          className={tab === "titles" ? "active" : undefined}
        >
          Titles
        </Link>
        <Link
          href={`/u/${profile.username}/favorites?tab=people`}
          className={tab === "people" ? "active" : undefined}
        >
          People
        </Link>
      </div>

      {tab === "titles" ? (
        titles.length === 0 ? (
          <p className="text-[var(--secondary)]">No favorite titles yet</p>
        ) : (
          <div className="grid grid-cols-3 gap-3 md:grid-cols-5">
            {titles.map((t) => {
              const id = appMediaId(t.media_type, t.tmdb_id);
              const src = posterUrl(t.media?.poster_path, "w185");
              return (
                <Link key={`${t.media_type}-${t.tmdb_id}`} href={`/title/${id}`} className="block">
                  {src ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={src} alt={t.media?.title ?? ""} className="w-full rounded-[10px]" />
                  ) : (
                    <div className="grid aspect-[2/3] place-items-center rounded-[10px] bg-[var(--bg-secondary)] text-sm">
                      {t.media?.title ?? t.tmdb_id}
                    </div>
                  )}
                </Link>
              );
            })}
          </div>
        )
      ) : people.length === 0 ? (
        <p className="text-[var(--secondary)]">No favorite people yet</p>
      ) : (
        <div className="grid grid-cols-3 gap-4 md:grid-cols-5">
          {people.map((p) => (
            <Link key={p.personId} href={`/person/${p.personId}`} className="text-center">
              {p.profilePath ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img
                  src={profileUrl(p.profilePath) ?? ""}
                  alt=""
                  className="mx-auto mb-2 h-20 w-20 rounded-full object-cover"
                />
              ) : (
                <div className="mx-auto mb-2 grid h-20 w-20 place-items-center rounded-full bg-[var(--bg-secondary)] font-bold">
                  {p.name.slice(0, 1)}
                </div>
              )}
              <p className="text-sm font-semibold">{p.name}</p>
            </Link>
          ))}
        </div>
      )}
    </div>
  );
}
