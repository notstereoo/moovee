import Link from "next/link";
import { posterUrl } from "@/lib/media";
import { filmsText, themeCssVars, themeForId } from "@/lib/themes";
import type { Collection } from "@/lib/types";

export type CollectionRailCard = {
  collection: Collection;
  posters: (string | null)[];
  count: number;
};

/** Горизонтальный ряд компактных подборок — не вертикальный стек по 3. */
export function CollectionRail({
  title = "Collections",
  href,
  cards,
}: {
  title?: string;
  href?: string;
  cards: CollectionRailCard[];
}) {
  if (!cards.length) return null;

  return (
    <section className="movie-row collection-rail">
      <div className="shell movie-row-head">
        {href ? (
          <Link href={href} className="row-title">
            <h2 className="title3">{title}</h2>
            <span className="chev" aria-hidden>
              ›
            </span>
          </Link>
        ) : (
          <h2 className="title3">{title}</h2>
        )}
      </div>
      <div className="rail collection-rail-track">
        {cards.map((card) => {
          const { collection, posters, count } = card;
          const theme = themeForId(collection.theme_id, collection.title || collection.id);
          const paths = [
            collection.cover_poster_path,
            ...posters.filter((p) => p && p !== collection.cover_poster_path),
          ]
            .filter((p): p is string => Boolean(p))
            .filter((p, i, arr) => arr.indexOf(p) === i)
            .slice(0, 4);
          const coverSrc = posterUrl(paths[0] ?? null, "w500");

          return (
            <Link
              key={collection.id}
              href={`/collections/${collection.id}`}
              className="showcase showcase-rail"
              style={themeCssVars(theme) as React.CSSProperties}
            >
              <span className="showcase-media" aria-hidden>
                {coverSrc ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={coverSrc} alt="" className="showcase-cover" />
                ) : (
                  <span className="showcase-fallback">
                    {collection.title.slice(0, 1).toUpperCase()}
                  </span>
                )}
                <span className="showcase-wash" />
                <span className="showcase-scrim" />
              </span>
              <div className="showcase-content showcase-rail-inner">
                <div className="showcase-info">
                  <h3>{collection.title}</h3>
                  <p className="meta">{filmsText(count)}</p>
                </div>
              </div>
            </Link>
          );
        })}
      </div>
    </section>
  );
}
