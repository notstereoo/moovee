import Link from "next/link";
import { notFound } from "next/navigation";
import { RatingForm } from "@/components/RatingForm";
import { TitleActions } from "@/components/TitleActions";
import { DEMO_MODE, demoReviews } from "@/lib/demo";
import { getAuthedClient } from "@/lib/auth";
import { isFavorite, isInWatched } from "@/lib/favorites";
import { backdropUrl, mediaParts, posterUrl, profileUrl, yearOf } from "@/lib/media";
import { communityRating, listReviews, myRating } from "@/lib/reviews";
import { detailsWithCredits } from "@/lib/tmdb";
import type { Credit } from "@/lib/types";

export default async function TitlePage({ params }: { params: Promise<{ id: string }> }) {
  const { id: raw } = await params;
  const id = Number(raw);
  if (!Number.isFinite(id) || id === 0) notFound();

  let movie;
  let cast: Credit[] = [];
  let crew: Credit[] = [];
  try {
    const packed = await detailsWithCredits(id);
    movie = packed.movie;
    cast = packed.cast.slice(0, 16);
    crew = packed.crew
      .filter((p) => p.job === "Director" || p.department === "Directing")
      .slice(0, 8);
  } catch {
    notFound();
  }

  let community = { average: null as number | null, votes: 0 };
  let mine: { rating: number } | null = null;
  let reviews = demoReviews.filter((r) => {
    const parts = mediaParts(id);
    return r.media_type === parts.mediaType && r.tmdb_id === parts.tmdbId;
  });
  let viewerId: string | null = null;
  let watched = false;
  let favorite = false;

  if (!DEMO_MODE) {
    const { supabase, user } = await getAuthedClient();
    viewerId = user?.id ?? null;
    const tasks: Promise<unknown>[] = [
      communityRating(supabase, id).catch(() => ({ average: null, votes: 0 })),
      listReviews(supabase, id).catch(() => []),
    ];
    if (user) {
      tasks.push(
        myRating(supabase, user.id, id).catch(() => null),
        isInWatched(supabase, user.id, id).catch(() => false),
        isFavorite(supabase, user.id, id).catch(() => false),
      );
    }
    const results = await Promise.all(tasks);
    community = results[0] as typeof community;
    reviews = results[1] as typeof reviews;
    if (user) {
      mine = results[2] as typeof mine;
      watched = results[3] as boolean;
      favorite = results[4] as boolean;
    }
  } else if (id === 27205 || id === 550) {
    community = { average: 9.2, votes: 2 };
    mine = { rating: 9 };
  }

  const backdrop = backdropUrl(movie.backdropPath);
  const poster = posterUrl(movie.posterPath, "w500");
  const year = yearOf(movie);

  return (
    <div className="detail-dark min-h-screen">
      {/* Backdrop */}
      <div className="relative aspect-[5/4] w-full overflow-hidden md:aspect-[21/9] md:max-h-[440px]">
        {backdrop ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={backdrop} alt="" className="absolute inset-0 h-full w-full object-cover" />
        ) : (
          <div className="absolute inset-0 bg-[#2c2c2e]" />
        )}
        <div className="absolute inset-0 bg-[linear-gradient(180deg,transparent_35%,rgba(0,0,0,0.72)_78%,#000_100%)]" />
      </div>

      {/* Content: mobile overlap −135; desktop sticky poster left */}
      <div className="shell relative z-[1] -mt-[135px] pb-12 md:-mt-[180px]">
        <div className="md:grid md:grid-cols-[220px_minmax(0,1fr)] md:items-start md:gap-10">
          {poster ? (
            <div className="mx-auto mb-5 w-[205px] md:sticky md:top-20 md:mx-0 md:mb-0 md:w-[220px]">
              <div className="overflow-hidden rounded-[12px] shadow-[0_10px_28px_rgba(0,0,0,0.5)]">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={poster} alt={movie.title} className="aspect-[2/3] w-full object-cover" />
              </div>
            </div>
          ) : null}

          <div className="space-y-[18px] text-center md:pt-2 md:text-left">
            {id < 0 ? (
              <p className="text-xs font-semibold uppercase tracking-[0.14em] text-[var(--secondary)]">
                Series
              </p>
            ) : null}
            <h1 className="text-[28px] font-bold leading-[1.1] tracking-[-0.03em] md:text-[44px]">
              {movie.title}
            </h1>
            <p className="text-[14px] text-[var(--secondary)]">
              {[year, movie.runtime ? `${movie.runtime} min` : null].filter(Boolean).join(" · ")}
            </p>

            <TitleActions
              movie={movie}
              viewerId={viewerId}
              initiallyWatched={watched}
              initiallyFavorite={favorite}
            />

            <div className="flex justify-center gap-3 md:justify-start">
              <div className="rating-box">
                <p className="text-xs text-[#64d2ff]">★ Novistar</p>
                <p className="mt-1 text-xl font-bold">
                  {community.average != null ? Number(community.average).toFixed(1) : "—"}
                </p>
                <p className="text-[10px] text-[var(--secondary)]">
                  {community.votes ? `${community.votes} ratings` : "No ratings"}
                </p>
              </div>
              {movie.voteAverage != null && movie.voteAverage > 0 ? (
                <div className="rating-box">
                  <p className="text-xs text-[var(--orange)]">★ TMDB</p>
                  <p className="mt-1 text-xl font-bold">{movie.voteAverage.toFixed(1)}</p>
                </div>
              ) : null}
            </div>

            {movie.genres?.length ? (
              <div className="flex flex-wrap justify-center gap-1.5 md:justify-start">
                {movie.genres.map((g) => (
                  <span
                    key={g.id}
                    className="rounded-full border border-white/35 px-[9px] py-1 text-xs font-medium"
                  >
                    {g.name}
                  </span>
                ))}
              </div>
            ) : null}
          </div>
        </div>

        <div className="mt-10 grid gap-8 md:grid-cols-[minmax(0,1.15fr)_minmax(280px,360px)] md:gap-10">
          <div className="space-y-8">
            {movie.overview ? (
              <section className="space-y-2">
                <h2 className="text-[17px] font-semibold">Description</h2>
                <p className="max-w-3xl text-[15px] leading-6 text-[var(--secondary)]">
                  {movie.overview}
                </p>
              </section>
            ) : null}

            {cast.length > 0 ? (
              <section className="space-y-3">
                <h2 className="text-[17px] font-semibold">Cast</h2>
                <div className="rail !px-0" style={{ paddingInline: 0 }}>
                  {cast.map((p) => (
                    <Link
                      key={`${p.id}-${p.character ?? ""}`}
                      href={`/person/${p.id}`}
                      className="w-[88px] shrink-0 text-center"
                    >
                      <div className="mx-auto h-[88px] w-[88px] overflow-hidden rounded-full bg-[var(--bg-secondary)]">
                        {profileUrl(p.profilePath) ? (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img
                            src={profileUrl(p.profilePath) ?? ""}
                            alt=""
                            className="h-full w-full object-cover"
                          />
                        ) : (
                          <div className="grid h-full place-items-center text-lg font-bold text-[var(--secondary)]">
                            {p.name.slice(0, 1)}
                          </div>
                        )}
                      </div>
                      <p className="mt-2 truncate text-xs font-semibold">{p.name}</p>
                      {p.character ? (
                        <p className="truncate text-[11px] text-[var(--secondary)]">{p.character}</p>
                      ) : null}
                    </Link>
                  ))}
                </div>
              </section>
            ) : null}

            {crew.length > 0 ? (
              <section className="space-y-3">
                <h2 className="text-[17px] font-semibold">Crew</h2>
                <div className="flex flex-wrap gap-2">
                  {crew.map((p) => (
                    <Link
                      key={`${p.id}-${p.job}`}
                      href={`/person/${p.id}`}
                      className="rounded-full border border-white/25 px-3 py-1.5 text-xs font-medium"
                    >
                      {p.name}
                      {p.job ? ` · ${p.job}` : ""}
                    </Link>
                  ))}
                </div>
              </section>
            ) : null}

            <section className="space-y-3" id="reviews">
              <div className="flex items-center gap-1">
                <h2 className="text-[17px] font-semibold">Reviews</h2>
                <span className="text-[var(--secondary)]">›</span>
              </div>
              {reviews.length === 0 ? (
                <p className="text-sm text-[var(--secondary)]">No reviews yet. Be the first!</p>
              ) : (
                <ul className="space-y-3">
                  {reviews.map((review) => (
                    <li key={review.id} className="rounded-[12px] bg-[#1c1c1e] p-3 md:p-4">
                      <div className="mb-1 flex items-center justify-between text-sm">
                        <Link
                          href={DEMO_MODE ? "/profile" : `/u/${review.profiles?.username ?? ""}`}
                          className="font-semibold"
                        >
                          @{review.profiles?.username ?? "user"}
                        </Link>
                        <span className="text-[var(--orange)]">★</span>
                      </div>
                      <p className="text-[14px] text-[var(--secondary)]">{review.body}</p>
                    </li>
                  ))}
                </ul>
              )}
            </section>
          </div>

          <div id="rate-panel" className="scroll-mt-24">
            <RatingForm movie={movie} initialRating={mine?.rating ?? null} dark />
          </div>
        </div>

        <p className="mt-10 text-center text-[11px] text-[var(--secondary)]">
          This product uses the TMDB API but is not endorsed or certified by TMDB.
        </p>
      </div>
    </div>
  );
}
