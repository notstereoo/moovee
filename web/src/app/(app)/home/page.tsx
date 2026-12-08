import Link from "next/link";
import { CollectionCard } from "@/components/CollectionCard";
import { FeaturedHero } from "@/components/FeaturedHero";
import { MovieRow } from "@/components/MovieRow";
import { Poster } from "@/components/Poster";
import { DEMO_MODE, demoCollections, demoItems } from "@/lib/demo";
import { discover, search, trending } from "@/lib/tmdb";

export default async function HomePage({
  searchParams,
}: {
  searchParams: Promise<{ kind?: string; q?: string }>;
}) {
  const params = await searchParams;
  const series = params.kind === "tv";
  const q = (params.q ?? "").trim();
  const searching = q.length >= 2;

  const [trend, neu, top, gems, found] = await Promise.all([
    searching ? Promise.resolve(null) : trending(1, series),
    searching
      ? Promise.resolve(null)
      : discover({
          series,
          page: 1,
          sort: series ? "first_air_date.desc" : "primary_release_date.desc",
        }),
    searching
      ? Promise.resolve(null)
      : discover({
          series,
          page: 1,
          sort: "vote_average.desc",
          "vote_count.gte": series ? 300 : 5000,
        }),
    searching
      ? Promise.resolve(null)
      : discover({
          series,
          page: 1,
          sort: "vote_average.desc",
          "vote_average.gte": series ? 8 : 7.6,
          "vote_count.gte": series ? 200 : 600,
        }),
    searching ? search(q, 1, series) : Promise.resolve(null),
  ]);

  const editorial = DEMO_MODE
    ? demoCollections.filter((c) => !c.is_watch_later && !c.is_watched)
    : [];

  const all = trend?.results ?? [];
  const featured = all[0] ?? null;
  const trendingList = all.slice(0, 12);
  const newList = (neu?.results?.length ? neu.results : [...all].reverse()).slice(0, 12);
  const topList = (top?.results?.length ? top.results : all.slice(1)).slice(0, 12);
  const gemsList = (gems?.results?.length ? [...gems.results].reverse() : [...all].reverse()).slice(
    0,
    12,
  );

  const moviesHref = q ? `/home?q=${encodeURIComponent(q)}` : "/home";
  const seriesHref = q ? `/home?kind=tv&q=${encodeURIComponent(q)}` : "/home?kind=tv";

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

        <form method="get" className="shell mobile-only home-search">
          <input type="hidden" name="kind" value={series ? "tv" : "movie"} />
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
          {featured ? <FeaturedHero movie={featured} /> : null}

          <MovieRow title="Trending now" movies={trendingList} href={moviesHref} />
          <MovieRow
            title={series ? "New series" : "New releases"}
            movies={newList}
            href={series ? seriesHref : moviesHref}
          />

          {editorial.length > 0 ? (
            <section className="shell home-collections">
              <Link href="/collections" className="row-title">
                <h2 className="title3">Collections</h2>
                <span className="chev" aria-hidden>
                  ›
                </span>
              </Link>
              <div className="cards-stack">
                {editorial.map((c, i) => (
                  <CollectionCard
                    key={c.id}
                    collection={c}
                    mirrored={i % 2 === 1}
                    count={demoItems[c.id]?.length ?? 0}
                    saves={i === 0 ? 4 : 12}
                    posters={(demoItems[c.id] ?? []).map((x) => x.media?.poster_path ?? null)}
                  />
                ))}
              </div>
            </section>
          ) : null}

          <MovieRow
            title={series ? "Top rated" : "Top rated of all time"}
            movies={topList}
          />
          <MovieRow title="Hidden gems" movies={gemsList} />
        </div>
      )}
    </div>
  );
}
