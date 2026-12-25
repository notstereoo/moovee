import Link from "next/link";
import { notFound } from "next/navigation";
import type { ReactNode } from "react";
import { ExpandableText } from "@/components/ExpandableText";
import { MovieRow } from "@/components/MovieRow";
import { EngagementBar } from "@/components/EngagementBar";
import { RatingForm } from "@/components/RatingForm";
import { SeasonEpisodes } from "@/components/SeasonEpisodes";
import { SocialProof } from "@/components/SocialProof";
import { TitleActions } from "@/components/TitleActions";
import { TitleStills } from "@/components/TitleStills";
import { WhereToWatch } from "@/components/WhereToWatch";
import { DEMO_MODE, demoReviews } from "@/lib/demo";
import { formatCertification } from "@/lib/discover";
import { getAuthedClient } from "@/lib/auth";
import { isFavorite, isInWatched } from "@/lib/favorites";
import { backdropUrl, mediaParts, posterUrl, profileUrl, yearOf } from "@/lib/media";
import { communityRating, listReviews, myRating } from "@/lib/reviews";
import { titleSocialProof, type ProofPerson } from "@/lib/socialProof";
import { collectionParts, detailsWithCredits, titleExtras } from "@/lib/tmdb";
import type { Credit, Movie } from "@/lib/types";

function pickBackdrop(movie: Movie, paths: string[]): string | null {
  const pool = paths.slice(0, 10).filter(Boolean);
  if (!pool.length) return movie.backdropPath;
  return pool[Math.floor(Math.random() * pool.length)] ?? movie.backdropPath;
}

export default async function TitlePage({ params }: { params: Promise<{ id: string }> }) {
  const { id: raw } = await params;
  const id = Number(raw);
  if (!Number.isFinite(id) || id === 0) notFound();

  let packed: Awaited<ReturnType<typeof detailsWithCredits>>;
  let extras: Awaited<ReturnType<typeof titleExtras>> | null = null;
  try {
    [packed, extras] = await Promise.all([
      detailsWithCredits(id),
      titleExtras(id).catch(() => null),
    ]);
  } catch {
    notFound();
  }

  const movie: Movie = {
    ...packed.movie,
    tagline: extras?.tagline ?? packed.movie.tagline ?? null,
    certification: extras?.certification ?? packed.movie.certification ?? null,
  };
  const cast: Credit[] = packed.cast.slice(0, 16);
  const crew: Credit[] = packed.crew
    .filter((person) => person.job === "Director" || person.department === "Directing")
    .slice(0, 8);

  let community = { average: null as number | null, votes: 0 };
  let mine: { rating: number } | null = null;
  let reviews = demoReviews.filter((review) => {
    const parts = mediaParts(id);
    return review.media_type === parts.mediaType && review.tmdb_id === parts.tmdbId;
  });
  let viewerId: string | null = null;
  let watched = false;
  let favorite = false;

  // Без миграции 0018 функции на сервере нет: тогда просто без плашки.
  const proofP: Promise<ProofPerson[]> = DEMO_MODE
    ? Promise.resolve([])
    : getAuthedClient()
        .then(({ supabase, user }) => (user ? titleSocialProof(supabase, id) : []))
        .catch(() => []);

  const franchiseP = extras?.franchise
    ? collectionParts(extras.franchise.id).catch(() => null)
    : Promise.resolve(null);

  const socialP = (async () => {
    if (DEMO_MODE) {
      if (id === 27205 || id === 550) {
        return {
          community: { average: 9.2, votes: 2 },
          mine: { rating: 9 } as { rating: number } | null,
          reviews,
          viewerId: null as string | null,
          watched: false,
          favorite: false,
        };
      }
      return { community, mine, reviews, viewerId, watched, favorite };
    }
    const { supabase, user } = await getAuthedClient();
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
    return {
      community: results[0] as typeof community,
      reviews: results[1] as typeof reviews,
      mine: user ? (results[2] as typeof mine) : null,
      viewerId: user?.id ?? null,
      watched: user ? (results[3] as boolean) : false,
      favorite: user ? (results[4] as boolean) : false,
    };
  })();

  const [franchise, social, proof] = await Promise.all([franchiseP, socialP, proofP]);
  community = social.community;
  mine = social.mine;
  reviews = social.reviews;
  viewerId = social.viewerId;
  watched = social.watched;
  favorite = social.favorite;

  const backdrop = backdropUrl(pickBackdrop(movie, extras?.backdrops.map((image) => image.path) ?? []));
  const poster = posterUrl(movie.posterPath, "w500");
  const year = yearOf(movie);
  const cert = formatCertification(movie.certification);
  const runtimeLabel =
    movie.runtime && movie.runtime > 0 ? (movie.id < 0 ? `${movie.runtime} min/ep` : `${movie.runtime} min`) : null;
  const facts: { key: string; node: ReactNode }[] = [];
  if (year) facts.push({ key: "year", node: year });
  if (cert) {
    facts.push({
      key: "cert",
      node: (
        <span className="cert-chip" aria-label={`Age rating ${cert}`}>
          {cert}
        </span>
      ),
    });
  }
  if (runtimeLabel) facts.push({ key: "runtime", node: runtimeLabel });

  const series = id < 0;
  const showFranchise = (franchise?.parts.length ?? 0) > 1;
  const showRails = showFranchise || (extras?.similar.length ?? 0) > 0 || (extras?.recommendations.length ?? 0) > 0;

  return (
    <div className="detail-dark min-h-screen">
      <div className="relative aspect-[5/4] w-full overflow-hidden md:aspect-[21/9] md:max-h-[440px]">
        {backdrop ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={backdrop} alt="" className="absolute inset-0 h-full w-full object-cover" />
        ) : (
          <div className="absolute inset-0 bg-[#2c2c2e]" />
        )}
        <div className="absolute inset-0 bg-[linear-gradient(180deg,transparent_35%,rgba(0,0,0,0.72)_78%,#000_100%)]" />
      </div>

      <div className="shell relative z-[1] -mt-[135px] pb-8 md:-mt-[180px]">
        <div className="md:grid md:grid-cols-[220px_minmax(0,1fr)] md:items-start md:gap-10">
          {poster ? (
            <div
              className="mx-auto mb-5 w-[205px] md:sticky md:top-20 md:mx-0 md:mb-0 md:w-[220px]"
            >
              <div className="overflow-hidden rounded-[12px] shadow-[0_10px_28px_rgba(0,0,0,0.5)]">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={poster} alt={movie.title} className="aspect-[2/3] w-full object-cover" />
              </div>
            </div>
          ) : null}

          <div className="space-y-[18px] text-center md:pt-2 md:text-left">
            {series ? (
              <p className="text-xs font-semibold uppercase tracking-[0.14em] text-[var(--secondary)]">
                Series
              </p>
            ) : null}
            <h1 className="text-[28px] font-bold leading-[1.1] tracking-[-0.03em] md:text-[44px]">
              {movie.title}
            </h1>
            <div className="flex flex-wrap items-center justify-center gap-x-2.5 gap-y-2 md:justify-start">
              {facts.length ? (
                <p className="flex flex-wrap items-center justify-center gap-x-1.5 gap-y-1 text-[14px] text-[var(--secondary)] md:justify-start">
                  {facts.map((fact, index) => (
                    <span key={fact.key} className="inline-flex items-center gap-1.5">
                      {index > 0 ? <span aria-hidden>·</span> : null}
                      {fact.node}
                    </span>
                  ))}
                </p>
              ) : null}
              <div className="flex gap-1.5">
                <span
                  className="rating-chip"
                  title={community.votes ? `Novistar · ${community.votes} ratings` : "Novistar · no ratings"}
                >
                  <span className="text-[#64d2ff]" aria-label="Novistar">★</span>
                  {community.average != null ? Number(community.average).toFixed(1) : "—"}
                </span>
                {movie.voteAverage != null && movie.voteAverage > 0 ? (
                  <span className="rating-chip" title="TMDB">
                    <span className="text-[var(--orange)]" aria-label="TMDB">★</span>
                    {movie.voteAverage.toFixed(1)}
                  </span>
                ) : null}
              </div>
            </div>

            <TitleActions
              movie={movie}
              viewerId={viewerId}
              initiallyWatched={watched}
              initiallyFavorite={favorite}
              trailerKey={extras?.trailer?.key ?? null}
            />

            {proof.length ? (
              <div className="flex justify-center md:justify-start">
                <SocialProof people={proof} title={movie.title} />
              </div>
            ) : null}

            {movie.genres?.length ? (
              <div className="flex flex-wrap justify-center gap-1.5 md:justify-start">
                {movie.genres.map((genre) => (
                  <span
                    key={genre.id}
                    className="rounded-full border border-white/35 px-[9px] py-1 text-xs font-medium"
                  >
                    {genre.name}
                  </span>
                ))}
              </div>
            ) : null}
          </div>
        </div>

        <div className="mt-10 grid gap-8 md:grid-cols-[minmax(0,1.15fr)_minmax(280px,360px)] md:gap-10">
          <div className="space-y-8">
            {movie.tagline || movie.overview ? (
              <section className="space-y-2">
                <h2 className="text-[17px] font-semibold">Description</h2>
                {movie.tagline ? (
                  <p className="max-w-3xl text-[15px] italic leading-6 text-[var(--secondary)]">“{movie.tagline}”</p>
                ) : null}
                {movie.overview ? <ExpandableText text={movie.overview} /> : null}
              </section>
            ) : null}

            {cast.length > 0 ? (
              <section className="space-y-3">
                <h2 className="text-[17px] font-semibold">Cast</h2>
                <div className="rail !px-0" style={{ paddingInline: 0 }}>
                  {cast.map((person) => (
                    <Link
                      key={`${person.id}-${person.character ?? ""}`}
                      href={`/person/${person.id}`}
                      className="w-[88px] shrink-0 text-center"
                    >
                      <div className="mx-auto h-[88px] w-[88px] overflow-hidden rounded-full bg-[var(--bg-secondary)]">
                        {profileUrl(person.profilePath) ? (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img
                            src={profileUrl(person.profilePath) ?? ""}
                            alt=""
                            className="h-full w-full object-cover"
                          />
                        ) : (
                          <div className="grid h-full place-items-center text-lg font-bold text-[var(--secondary)]">
                            {person.name.slice(0, 1)}
                          </div>
                        )}
                      </div>
                      <p className="mt-2 truncate text-xs font-semibold">{person.name}</p>
                      {person.character ? (
                        <p className="truncate text-[11px] text-[var(--secondary)]">{person.character}</p>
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
                  {crew.map((person) => (
                    <Link
                      key={`${person.id}-${person.job}`}
                      href={`/person/${person.id}`}
                      className="rounded-full border border-white/25 px-3 py-1.5 text-xs font-medium"
                    >
                      {person.name}
                      {person.job ? ` · ${person.job}` : ""}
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
                      <EngagementBar
                        target="review"
                        id={review.id}
                        ownerId={review.author_id}
                        compact
                      />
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

        <div className="mt-10 space-y-10">
          {extras?.providers ? <WhereToWatch providers={extras.providers} /> : null}
          {series && extras?.seasons.length ? <SeasonEpisodes tvId={id} seasons={extras.seasons} /> : null}
          <TitleStills id={id} />
        </div>
      </div>

      {showRails ? (
        <div className="title-rails">
          {showFranchise && franchise ? (
            <MovieRow title={franchise.name} movies={franchise.parts} highlightId={movie.id} />
          ) : null}
          <MovieRow
            title={series ? "Similar series" : "Similar movies"}
            movies={extras?.similar ?? []}
          />
          <MovieRow title="Recommended for you" movies={extras?.recommendations ?? []} />
        </div>
      ) : null}

      <p className="shell pb-10 text-center text-[11px] text-[var(--secondary)]">
        This product uses the TMDB API but is not endorsed or certified by TMDB.
      </p>
    </div>
  );
}
