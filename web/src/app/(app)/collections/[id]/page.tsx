import Link from "next/link";
import { notFound } from "next/navigation";
import { getCollection, getCollectionItems } from "@/lib/collections";
import { DEMO_MODE, demoCollections, demoItems, demoMovieById } from "@/lib/demo";
import { appMediaId, posterUrl, yearOf } from "@/lib/media";
import { createClient } from "@/lib/supabase/server";
import { filmsText, themeForId } from "@/lib/themes";
import type { Movie } from "@/lib/types";

export default async function CollectionDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;

  let collection = DEMO_MODE ? demoCollections.find((c) => c.id === id) ?? null : null;
  let items = DEMO_MODE ? demoItems[id] ?? [] : [];

  if (!DEMO_MODE) {
    const supabase = await createClient();
    collection = await getCollection(supabase, id);
    if (collection) items = await getCollectionItems(supabase, id);
  }

  if (!collection) notFound();

  const theme = themeForId(collection.theme_id, collection.title);
  const movies: Movie[] = items.map((item) => {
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

  return (
    <div
      className="min-h-screen"
      style={{
        ["--c1" as string]: theme.c1,
        ["--c2" as string]: theme.c2,
        background: `linear-gradient(180deg, ${theme.c1} 0%, ${theme.c2} 36%, var(--bg) 72%)`,
      }}
    >
      <div className="shell space-y-5 py-5 md:space-y-8 md:py-10">
        <Link href="/collections" className="inline-flex text-sm font-semibold text-[#1c1c1e]/90">
          ‹ Collections
        </Link>

        <div className="max-w-2xl">
          <h1 className="large-title text-[#1c1c1e]">{collection.title}</h1>
          <p className="mt-2 text-sm font-medium text-black/60">
            {filmsText(movies.length)} · {collection.is_public ? "Public" : "Private"}
          </p>
          {collection.details ? (
            <p className="mt-3 max-w-xl text-[15px] leading-relaxed text-black/75">
              {collection.details}
            </p>
          ) : null}
        </div>

        <div className="grid gap-3 pt-1 md:grid-cols-2 md:gap-4">
          {movies.map((movie, i) => {
            const src = posterUrl(movie.posterPath, "w342");
            const mirrored = i % 2 === 1;
            return (
              <Link
                key={`${movie.id}-${i}`}
                href={`/title/${movie.id}`}
                className={`flex items-center gap-4 rounded-[16px] bg-[color-mix(in_oklab,white_62%,transparent)] p-3 shadow-[0_8px_24px_rgba(0,0,0,0.08)] backdrop-blur-md ${
                  mirrored ? "md:flex-row-reverse md:text-right" : ""
                }`}
              >
                <span
                  className="poster shrink-0 shadow-md"
                  style={{ width: "var(--poster-large-row)" }}
                >
                  {src ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={src} alt={movie.title} />
                  ) : null}
                </span>
                <div className="min-w-0 flex-1">
                  <p className="text-[17px] font-bold text-[#1c1c1e] md:text-[19px]">{movie.title}</p>
                  {yearOf(movie) ? (
                    <p className="mt-1 text-sm text-black/55">{yearOf(movie)}</p>
                  ) : null}
                </div>
              </Link>
            );
          })}
          {movies.length === 0 ? (
            <p className="py-10 text-center text-black/60 md:col-span-2">Nothing here yet</p>
          ) : null}
        </div>
      </div>
    </div>
  );
}
