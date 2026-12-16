import Link from "next/link";
import { posterUrl, yearOf } from "@/lib/media";
import type { Movie } from "@/lib/types";

export function Poster({
  movie,
  showMeta = true,
  saveSlot,
  wide = false,
  highlight = false,
}: {
  movie: Pick<Movie, "id" | "title" | "posterPath" | "releaseDate">;
  showMeta?: boolean;
  saveSlot?: React.ReactNode;
  wide?: boolean;
  highlight?: boolean;
}) {
  const src = posterUrl(movie.posterPath, wide ? "w342" : "w185");
  const year = yearOf(movie);

  return (
    <article className={`${wide ? "poster-card poster-card-wide" : "poster-card"}${highlight ? " is-current" : ""}`}>
      <div className="poster-frame">
        <Link href={`/title/${movie.id}`} className="poster-link" aria-label={movie.title}>
          <span className="poster">
            {src ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={src} alt="" loading="lazy" decoding="async" />
            ) : (
              <span className="poster-fallback">{movie.title}</span>
            )}
          </span>
        </Link>
        {saveSlot}
      </div>
      {showMeta ? (
        <Link href={`/title/${movie.id}`} className="poster-meta">
          <span className="t">{movie.title}</span>
          {year ? <span className="y">{year}</span> : null}
        </Link>
      ) : null}
    </article>
  );
}

export function SaveChip({ onClick }: { onClick?: () => void }) {
  return (
    <button
      type="button"
      className="save-chip"
      aria-label="Save"
      onClick={(e) => {
        e.preventDefault();
        e.stopPropagation();
        onClick?.();
      }}
    >
      +
    </button>
  );
}
