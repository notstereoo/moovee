import Link from "next/link";
import { backdropUrl, yearOf } from "@/lib/media";
import type { Movie } from "@/lib/types";

export function FeaturedHero({ movie }: { movie: Movie }) {
  const src = backdropUrl(movie.backdropPath) ?? backdropUrl(movie.posterPath);
  const year = yearOf(movie);

  return (
    <section className="featured">
      <Link href={`/title/${movie.id}`} className="featured-link" aria-label={movie.title}>
        <span className="featured-media" aria-hidden>
          {src ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={src} alt="" />
          ) : null}
          <span className="featured-shade" />
        </span>
        <span className="featured-copy">
          <span className="eyebrow">Featured</span>
          <span className="featured-title">{movie.title}</span>
          <span className="featured-meta">
            {year ? <span>{year}</span> : null}
            {movie.voteAverage ? <span>★ {movie.voteAverage.toFixed(1)}</span> : null}
          </span>
        </span>
      </Link>
    </section>
  );
}
