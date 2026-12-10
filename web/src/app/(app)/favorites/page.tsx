import Link from "next/link";
import { redirect } from "next/navigation";
import { Poster } from "@/components/Poster";
import { DEMO_MODE, demoMovies } from "@/lib/demo";
import { listAllFavoriteTitles, listFavoritePeople } from "@/lib/favorites";
import { appMediaId, profileUrl } from "@/lib/media";
import { createClient } from "@/lib/supabase/server";
import type { Movie } from "@/lib/types";

export default async function FavoritesPage({
  searchParams,
}: {
  searchParams: Promise<{ tab?: string }>;
}) {
  const params = await searchParams;
  const tab = params.tab === "people" ? "people" : "titles";

  if (DEMO_MODE) {
    return (
      <div className="shell space-y-4 py-6">
        <Link href="/profile" className="text-sm font-semibold text-[var(--tint)]">
          ‹ Profile
        </Link>
        <h1 className="text-2xl font-bold">Favorites</h1>
        <div className="grid grid-cols-3 gap-3 md:grid-cols-5">
          {demoMovies.slice(0, 8).map((m) => (
            <Link key={m.id} href={`/title/${m.id}`}>
              <Poster movie={m} />
            </Link>
          ))}
        </div>
      </div>
    );
  }

  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect("/login");

  const [titles, actors, directors] = await Promise.all([
    listAllFavoriteTitles(supabase, user.id).catch(() => []),
    listFavoritePeople(supabase, user.id, "actors").catch(() => []),
    listFavoritePeople(supabase, user.id, "directors").catch(() => []),
  ]);
  const people = [...actors, ...directors];

  const movies: Movie[] = titles.map((t) => ({
    id: appMediaId(t.media_type, t.tmdb_id),
    title: t.media?.title ?? `Title ${t.tmdb_id}`,
    overview: null,
    posterPath: t.media?.poster_path ?? null,
    backdropPath: null,
    releaseDate: t.media?.year ?? null,
    voteAverage: null,
    runtime: null,
    genres: null,
  }));

  return (
    <div className="shell space-y-5 py-6 pb-16">
      <Link href="/profile" className="text-sm font-semibold text-[var(--tint)]">
        ‹ Profile
      </Link>
      <h1 className="text-2xl font-bold">Favorites</h1>
      <div className="segmented max-w-sm">
        <Link href="/favorites" className={tab === "titles" ? "active" : undefined}>
          Titles
        </Link>
        <Link href="/favorites?tab=people" className={tab === "people" ? "active" : undefined}>
          People
        </Link>
      </div>

      {tab === "titles" ? (
        movies.length === 0 ? (
          <p className="text-[var(--secondary)]">No favorite titles yet</p>
        ) : (
          <div className="grid grid-cols-3 gap-3 md:grid-cols-5">
            {movies.map((m) => (
              <Link key={m.id} href={`/title/${m.id}`}>
                <Poster movie={m} />
                <p className="mt-1 truncate text-xs font-medium">{m.title}</p>
              </Link>
            ))}
          </div>
        )
      ) : people.length === 0 ? (
        <p className="text-[var(--secondary)]">No favorite people yet</p>
      ) : (
        <div className="grid grid-cols-3 gap-4 md:grid-cols-5">
          {people.map((p) => (
            <Link key={`${p.personId}-${p.department}`} href={`/person/${p.personId}`} className="text-center">
              <div className="mx-auto h-24 w-24 overflow-hidden rounded-full bg-[var(--bg-secondary)]">
                {profileUrl(p.profilePath) ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={profileUrl(p.profilePath) ?? ""} alt="" className="h-full w-full object-cover" />
                ) : (
                  <div className="grid h-full place-items-center text-xl font-bold">{p.name.slice(0, 1)}</div>
                )}
              </div>
              <p className="mt-2 truncate text-sm font-semibold">{p.name}</p>
            </Link>
          ))}
        </div>
      )}
    </div>
  );
}
