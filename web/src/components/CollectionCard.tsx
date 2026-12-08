import Link from "next/link";
import { PosterFan } from "./PosterFan";
import { filmsText, savesText, themeForId } from "@/lib/themes";
import type { Collection } from "@/lib/types";

export function CollectionCard({
  collection,
  posters = [],
  count = 0,
  saves = 0,
  mirrored = false,
}: {
  collection: Collection;
  posters?: (string | null)[];
  count?: number;
  saves?: number;
  mirrored?: boolean;
}) {
  const theme = themeForId(collection.theme_id, collection.title || collection.id);
  const paths = [
    collection.cover_poster_path,
    ...posters.filter((p) => p && p !== collection.cover_poster_path),
  ].slice(0, 5);

  return (
    <Link
      href={`/collections/${collection.id}`}
      className="showcase"
      style={{ ["--c1" as string]: theme.c1, ["--c2" as string]: theme.c2 }}
    >
      <span className="showcase-blob" aria-hidden />
      <div className={`showcase-inner${mirrored ? " mirrored" : ""}`}>
        <PosterFan paths={paths} title={collection.title} mainWidth={78} mirrored={mirrored} />
        <div className="showcase-info">
          <h3>{collection.title}</h3>
          <p className="meta">
            {!collection.is_public ? "Private · " : null}
            {filmsText(count)} · {savesText(saves)}
          </p>
          {collection.details ? <p className="desc">{collection.details}</p> : null}
        </div>
      </div>
    </Link>
  );
}
