import Link from "next/link";
import { Suspense } from "react";
import { CollectionRail } from "@/components/CollectionRail";
import { FeaturedHero } from "@/components/FeaturedHero";
import { MovieRow } from "@/components/MovieRow";
import { Poster } from "@/components/Poster";
import { RotatingRow } from "@/components/RotatingRow";
import { getAuthedClient } from "@/lib/auth";
import { getCuratedRow, getHomeCollectionRail } from "@/lib/curated";
import { DEMO_MODE } from "@/lib/demo";
import {
  fetchRecommendationTitles,
  fetchRecommendedCollectionIds,
  fetchTrendingCollectionIds,
  loadCollectionRailCards,
  picksTitle,
} from "@/lib/recommendations";
import { homeCatalog, search } from "@/lib/tmdb";

async function HomePersonalized({
  series,
  collectionsHref,
}: {
  series: boolean;
  collectionsHref: string;
}) {
  if (DEMO_MODE) return null;

  const { supabase, user } = await getAuthedClient();
  if (!user) return null;

  const [picksMovies, actorsMovies, forYouIds, trendingIds] = await Promise.all([
    fetchRecommendationTitles(supabase, "picks", series),
    fetchRecommendationTitles(supabase, "actors", series),
    fetchRecommendedCollectionIds(supabase),
    fetchTrendingCollectionIds(supabase, 24),
  ]);

  const [forYouCards, trendingCards] = await Promise.all([
    loadCollectionRailCards(
      supabase,
      forYouIds.map((x) => x.id),
      12,
    ),
    loadCollectionRailCards(
      supabase,
      trendingIds.map((x) => x.id),
      12,
    ),
  ]);

  return (
    <>
      {picksMovies?.titles.length ? (
        <RotatingRow
          userId={user.id}
          title={picksTitle(picksMovies.mode)}
          movies={picksMovies.titles.map((t) => t.movie)}
        />
      ) : null}

      {actorsMovies?.titles.length ? (
        <RotatingRow
          userId={user.id}
          title="Starring Actors You Love"
          movies={actorsMovies.titles.map((t) => t.movie)}
        />
      ) : null}

      {forYouCards.length > 0 ? (
        <CollectionRail title="Collections for You" href={collectionsHref} cards={forYouCards} />
      ) : null}

      {trendingCards.length > 0 ? (
        <CollectionRail title="Trending Collections" href={collectionsHref} cards={trendingCards} />
      ) : null}
    </>
  );
}

export default async function HomePage({
  searchParams,
}: {
  searchParams: Promise<{ kind?: string; q?: string }>;
}) {
  const params = await searchParams;
  const series = params.kind === "tv";
  const q = (params.q ?? "").trim();
  const searching = q.length >= 2;

  const [catalog, found] = await Promise.all([
    searching ? Promise.resolve(null) : homeCatalog(series),
    searching ? search(q, 1, series) : Promise.resolve(null),
  ]);

  const collectionsHref = series
    ? "/collections?tab=discover&kind=tv"
    : "/collections?tab=discover";
  const moviesHref = q ? `/home?q=${encodeURIComponent(q)}` : "/home";
  const seriesHref = q ? `/home?kind=tv&q=${encodeURIComponent(q)}` : "/home?kind=tv";

  const rail = searching ? [] : getHomeCollectionRail(series);
  const genreA = searching
    ? null
    : getCuratedRow(series ? "tv-crime" : "movie-horror");
  const genreB = searching
    ? null
    : getCuratedRow(series ? "tv-comedy" : "movie-scifi");

  const featured = catalog?.trending.slice(0, 5) ?? [];

  return (
    <div className="home">
      <header className="home-top soft-top">
        <div className="shell home-top-inner">
          <div className="mobile-only flex justify-center">
            <div className="segmented home-seg">
              <Link href={moviesHref} className={!series ? "active" : undefined}>
                Movies
              </Link>
              <Link href={seriesHref} className={series ? "active" : undefined}>
                Series
              </Link>
            </div>
          </div>

          <div className="desktop-only flex w-full items-end gap-5">
            <h1 className="page-title">Home</h1>
            <div className="segmented home-seg">
              <Link href={moviesHref} className={!series ? "active" : undefined}>
                Movies
              </Link>
              <Link href={seriesHref} className={series ? "active" : undefined}>
                Series
              </Link>
            </div>
          </div>
        </div>

        <form method="get" action="/search" className="shell mobile-only home-search">
          <input type="hidden" name="scope" value={series ? "series" : "movies"} />
          <label className="search-field">
            <span className="search-ico" aria-hidden>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2">
                <circle cx="11" cy="11" r="6.5" />
                <path d="M16.5 16.5 20 20" strokeLinecap="round" />
              </svg>
            </span>
            <input
              name="q"
              defaultValue={q}
              placeholder={series ? "Series title" : "Movie title"}
              className="search-input"
            />
          </label>
        </form>
      </header>

      {searching ? (
        <div className="shell home-search-results">
          {found && found.results.length > 0 ? (
            <div className="search-grid">
              {found.results.map((movie) => (
                <Poster key={movie.id} movie={movie} wide />
              ))}
            </div>
          ) : (
            <p className="empty">Nothing found</p>
          )}
        </div>
      ) : (
        <div className="home-feed">
          {featured.length > 0 ? <FeaturedHero movies={featured} /> : null}

          <MovieRow title="Trending now" movies={catalog?.trending ?? []} />

          <Suspense fallback={null}>
            <HomePersonalized series={series} collectionsHref={collectionsHref} />
          </Suspense>

          <MovieRow
            title={series ? "New series" : "New releases"}
            movies={catalog?.newest ?? []}
          />

          <CollectionRail title="Collections" href={collectionsHref} cards={rail} />

          <MovieRow
            title={series ? "Top rated" : "Top rated of all time"}
            movies={catalog?.topRated ?? []}
          />

          {series ? (
            <>
              <MovieRow title="Anime" movies={catalog?.soonOrAnime ?? []} />
              {genreA ? (
                <MovieRow
                  title={genreA.title}
                  movies={genreA.movies}
                  href="/collections/tv-crime"
                />
              ) : null}
            </>
          ) : (
            <>
              {genreA ? (
                <MovieRow
                  title={genreA.title}
                  movies={genreA.movies}
                  href="/collections/movie-horror"
                />
              ) : null}
              <MovieRow title="Coming soon" movies={catalog?.soonOrAnime ?? []} />
            </>
          )}

          <MovieRow title="Hidden gems" movies={catalog?.gems ?? []} />

          {genreB ? (
            <MovieRow
              title={genreB.title}
              movies={genreB.movies}
              href={`/collections/${series ? "tv-comedy" : "movie-scifi"}`}
            />
          ) : null}

          <MovieRow
            title={series ? "Korean dramas" : "Under 90 minutes"}
            movies={catalog?.shortOrExtra ?? []}
          />
        </div>
      )}
    </div>
  );
}
