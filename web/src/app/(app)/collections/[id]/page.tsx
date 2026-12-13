import Link from "next/link";
import { notFound } from "next/navigation";
import { CollectionEditor } from "@/components/CollectionEditor";
import { EngagementBar } from "@/components/EngagementBar";
import { PosterFan } from "@/components/PosterFan";
import { SaveCollectionButton } from "@/components/SaveCollectionButton";
import { getCollection, getCollectionItems, upsertMedia } from "@/lib/collections";
import {
  curatedAsCollection,
  curatedMovies,
  getCuratedEntry,
  isCuratedCollectionId,
} from "@/lib/curated";
import { DEMO_MODE, demoCollections, demoItems, demoMovieById } from "@/lib/demo";
import { appMediaId, posterUrl, yearOf } from "@/lib/media";
import { isCollectionSaved } from "@/lib/social";
import { createClient } from "@/lib/supabase/server";
import { details } from "@/lib/tmdb";
import { filmsText, themeCssVars, themeForId } from "@/lib/themes";
import type { Movie } from "@/lib/types";
import type { SupabaseClient } from "@supabase/supabase-js";

async function fillMissingPosters(
  supabase: SupabaseClient,
  movies: Movie[],
  collectionId: string,
  coverPath: string | null,
): Promise<{ movies: Movie[]; coverPath: string | null }> {
  const missing = movies.filter((m) => !m.posterPath).slice(0, 8);
  if (missing.length === 0) return { movies, coverPath };

  const repaired = await Promise.all(
    missing.map(async (m) => {
      try {
        const full = await details(m.id);
        if (full.posterPath || full.backdropPath) {
          await upsertMedia(supabase, { ...m, ...full, title: full.title || m.title });
          return {
            id: m.id,
            posterPath: full.posterPath,
            backdropPath: full.backdropPath,
            title: full.title,
          };
        }
      } catch {
        /* keep stub */
      }
      return null;
    }),
  );

  const byId = new Map(repaired.filter(Boolean).map((r) => [r!.id, r!] as const));
  const next = movies.map((m) => {
    const hit = byId.get(m.id);
    return hit
      ? { ...m, posterPath: hit.posterPath ?? m.posterPath, title: hit.title || m.title }
      : m;
  });

  let nextCover = coverPath;
  if (!nextCover) {
    const first = next.find((m) => m.posterPath)?.posterPath ?? null;
    if (first) {
      nextCover = first;
      await supabase
        .from("collections")
        .update({ cover_poster_path: first })
        .eq("id", collectionId)
        .is("cover_poster_path", null);
    }
  }

  return { movies: next, coverPath: nextCover };
}

export default async function CollectionDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const curated = isCuratedCollectionId(id) ? getCuratedEntry(id) : null;

  let collection = curated
    ? curatedAsCollection(curated)
    : DEMO_MODE
      ? (demoCollections.find((c) => c.id === id) ?? null)
      : null;
  let items = curated ? [] : DEMO_MODE ? (demoItems[id] ?? []) : [];
  let movies: Movie[] = curated ? curatedMovies(curated) : [];
  let viewerId: string | null = null;
  let isOwner = false;
  let saved = false;

  if (!curated && !DEMO_MODE) {
    const supabase = await createClient();
    const {
      data: { user },
    } = await supabase.auth.getUser();
    viewerId = user?.id ?? null;
    collection = await getCollection(supabase, id);
    if (collection) {
      items = await getCollectionItems(supabase, id);
      isOwner = Boolean(user && collection.owner_id === user.id);
      if (user && !isOwner) {
        saved = await isCollectionSaved(supabase, user.id, collection.id).catch(() => false);
      }
    }
  }

  if (!collection) notFound();

  if (!curated) {
    movies = items.map((item) => {
      const movieId = appMediaId(item.media_type, item.tmdb_id);
      return (
        demoMovieById(movieId) ?? {
          id: movieId,
          title: item.media?.title ?? `Title ${item.tmdb_id}`,
          overview: null,
          posterPath: item.media?.poster_path ?? null,
          backdropPath: null,
          releaseDate: item.media?.year ?? null,
          voteAverage: null,
          runtime: null,
          genres: null,
        }
      );
    });
  }

  if (!curated && !DEMO_MODE && movies.some((m) => !m.posterPath)) {
    const supabase = await createClient();
    const filled = await fillMissingPosters(
      supabase,
      movies,
      collection.id,
      collection.cover_poster_path,
    );
    movies = filled.movies;
    if (filled.coverPath) collection = { ...collection, cover_poster_path: filled.coverPath };
  }

  const theme = themeForId(collection.theme_id, collection.title);
  const coverPaths = [
    collection.cover_poster_path,
    ...movies.map((m) => m.posterPath),
  ]
    .filter((p): p is string => Boolean(p))
    .filter((p, i, arr) => arr.indexOf(p) === i)
    .slice(0, 5);
  const heroCover = posterUrl(coverPaths[0] ?? null, "w500");

  return (
    <div
      className="collection-detail"
      style={themeCssVars(theme) as React.CSSProperties}
    >
      <div className="collection-detail-wash" aria-hidden />
      <div className="shell collection-detail-inner">
        <Link href="/collections" className="collection-back">
          ‹ Collections
        </Link>

        <header className="collection-hero">
          <div className="collection-hero-art">
            {coverPaths.length > 1 ? (
              <PosterFan paths={coverPaths} title={collection.title} mainWidth={112} glow />
            ) : heroCover ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={heroCover} alt="" className="collection-hero-cover" />
            ) : (
              <div className="collection-hero-cover collection-hero-cover-empty">
                {collection.title.slice(0, 1).toUpperCase()}
              </div>
            )}
          </div>

          <div className="collection-hero-main">
            <div className="collection-hero-copy">
              <h1 className="collection-title">{collection.title}</h1>
              <p className="collection-meta">
                {filmsText(movies.length)} · {collection.is_public ? "Public" : "Private"}
              </p>
              {collection.details ? (
                <p className="collection-desc">{collection.details}</p>
              ) : null}
              {!curated && !DEMO_MODE ? (
                <EngagementBar
                  target="collection"
                  id={collection.id}
                  ownerId={collection.owner_id}
                />
              ) : null}
            </div>
            <div className="collection-hero-actions">
              {isOwner && !DEMO_MODE && !curated ? (
                <>
                  <CollectionEditor collection={collection} />
                </>
              ) : null}
              {viewerId && !isOwner && !DEMO_MODE && !curated ? (
                <SaveCollectionButton
                  collectionId={collection.id}
                  viewerId={viewerId}
                  initiallySaved={saved}
                />
              ) : null}
            </div>
          </div>
        </header>

        {movies.length > 0 ? (
          <div className="collection-poster-grid">
            {movies.map((movie, i) => {
              const src = posterUrl(movie.posterPath, "w342");
              return (
                <Link
                  key={`${movie.id}-${i}`}
                  href={`/title/${movie.id}`}
                  className="collection-poster-card"
                >
                  <span className="collection-poster-frame">
                    {src ? (
                      // eslint-disable-next-line @next/next/no-img-element
                      <img src={src} alt="" />
                    ) : (
                      <span className="collection-poster-empty">No poster</span>
                    )}
                  </span>
                  <span className="collection-poster-title">{movie.title}</span>
                  {yearOf(movie) ? (
                    <span className="collection-poster-year">{yearOf(movie)}</span>
                  ) : null}
                </Link>
              );
            })}
          </div>
        ) : (
          <p className="collection-empty">Nothing here yet — save a title with +</p>
        )}
      </div>
    </div>
  );
}
