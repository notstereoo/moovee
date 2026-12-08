import Link from "next/link";
import { notFound } from "next/navigation";
import { RatingForm } from "@/components/RatingForm";
import { SaveToCollection } from "@/components/SaveToCollection";
import { DEMO_MODE, demoReviews } from "@/lib/demo";
import { backdropUrl, mediaParts, posterUrl, yearOf } from "@/lib/media";
import { communityRating, listReviews, myRating } from "@/lib/reviews";
import { createClient } from "@/lib/supabase/server";
import { details } from "@/lib/tmdb";

export default async function TitlePage({ params }: { params: Promise<{ id: string }> }) {
  const { id: raw } = await params;
  const id = Number(raw);
  if (!Number.isFinite(id) || id === 0) notFound();

  let movie;
  try {
    movie = await details(id);
  } catch {
    notFound();
  }

  let community = { average: null as number | null, votes: 0 };
  let mine: { rating: number } | null = null;
  let reviews = demoReviews.filter((r) => {
    const parts = mediaParts(id);
    return r.media_type === parts.mediaType && r.tmdb_id === parts.tmdbId;
  });

  if (!DEMO_MODE) {
    const supabase = await createClient();
    const {
      data: { user },
    } = await supabase.auth.getUser();
    [community, mine, reviews] = await Promise.all([
      communityRating(supabase, id).catch(() => ({ average: null, votes: 0 })),
      user ? myRating(supabase, user.id, id).catch(() => null) : Promise.resolve(null),
      listReviews(supabase, id).catch(() => []),
    ]);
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

            <div className="flex items-center justify-center gap-[18px] md:justify-start">
              <button type="button" className="glass-circle" title="Watched" aria-label="Watched">
                <EyeIcon />
              </button>
              <SaveToCollection movie={movie} variant="glass" />
              <button
                type="button"
                className="glass-circle text-[var(--pink)]"
                title="Favorite"
                aria-label="Favorite"
              >
                <HeartIcon />
              </button>
              <button
                type="button"
                className="glass-circle text-[var(--yellow)]"
                title="Rate"
                aria-label="Rate"
              >
                <StarIcon />
              </button>
            </div>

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

            <section className="space-y-3">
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

          <div>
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

function EyeIcon() {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8">
      <path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z" />
      <circle cx="12" cy="12" r="3" />
    </svg>
  );
}
function HeartIcon() {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor">
      <path d="M12 21s-7.2-4.4-9.4-8.2C1 9.5 2.4 6 6 6c2 0 3.2 1.2 4 2.2C10.8 7.2 12 6 14 6c3.6 0 5 3.5 3.4 6.8C19.2 16.6 12 21 12 21Z" />
    </svg>
  );
}
function StarIcon() {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor">
      <path d="m12 3 2.5 6.5L21 10l-5 4.2L17.5 21 12 17.3 6.5 21 8 14.2 3 10l6.5-.5L12 3Z" />
    </svg>
  );
}
