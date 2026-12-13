import Link from "next/link";
import { collectionTitle } from "@/lib/collections";
import { posterUrl } from "@/lib/media";
import { filmsText, savesText, themeCssVars, themeForId } from "@/lib/themes";
import type { Collection } from "@/lib/types";

export function CollectionCard({
  collection,
  posters = [],
  count = 0,
  saves = 0,
  mirrored = false,
  showsSave = false,
  isSaved = false,
}: {
  collection: Collection;
  posters?: (string | null)[];
  count?: number;
  saves?: number;
  mirrored?: boolean;
  showsSave?: boolean;
  isSaved?: boolean;
}) {
  const theme = themeForId(collection.theme_id, collection.title || collection.id);
  const paths = [
    collection.cover_poster_path,
    ...posters.filter((p) => p && p !== collection.cover_poster_path),
  ]
    .filter((p): p is string => Boolean(p))
    .filter((p, i, arr) => arr.indexOf(p) === i)
    .slice(0, 5);

  const cover = paths[0] ?? null;
  const coverSrc = posterUrl(cover, "w500");
  const stack = paths.slice(1, 4);

  return (
    <Link
      href={`/collections/${collection.id}`}
      className={`showcase${mirrored ? " is-mirrored" : ""}`}
      style={themeCssVars(theme) as React.CSSProperties}
    >
      <span className="showcase-media" aria-hidden>
        {coverSrc ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={coverSrc} alt="" className="showcase-cover" />
        ) : (
          <span className="showcase-fallback">{collectionTitle(collection).slice(0, 1).toUpperCase()}</span>
        )}
        <span className="showcase-wash" />
        <span className="showcase-scrim" />
      </span>

      <div className="showcase-content">
        <div className="showcase-info">
          <h3>{collectionTitle(collection)}</h3>
          <p className="meta">
            {!collection.is_public ? "Private · " : null}
            {filmsText(count)} · {savesText(saves)}
          </p>
          {collection.details ? <p className="desc">{collection.details}</p> : null}
        </div>

        {stack.length > 0 ? (
          <div className="showcase-stack" aria-hidden>
            {stack.map((path, i) => {
              const src = posterUrl(path, "w185");
              return src ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img key={`${path}-${i}`} src={src} alt="" style={{ zIndex: stack.length - i }} />
              ) : null;
            })}
          </div>
        ) : null}
      </div>

      {showsSave ? (
        <span className={`showcase-save${mirrored ? " leading" : ""}${isSaved ? " is-saved" : ""}`} aria-hidden>
          {isSaved ? "✓" : "+"}
        </span>
      ) : null}
    </Link>
  );
}
