"use client";

import Link from "next/link";
import { useState } from "react";
import { Poster, SaveChip } from "./Poster";
import { SaveToCollection } from "./SaveToCollection";
import type { Movie } from "@/lib/types";

export function MovieRow({
  title,
  movies,
  href,
  highlightId,
}: {
  title: string;
  movies: Movie[];
  href?: string;
  highlightId?: number;
}) {
  const [saveMovie, setSaveMovie] = useState<Movie | null>(null);

  if (!movies.length) return null;

  return (
    <section className="movie-row">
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
      <div className="rail">
        {movies.map((movie) => (
          <Poster
            key={movie.id}
            movie={movie}
            highlight={highlightId != null && movie.id === highlightId}
            saveSlot={<SaveChip onClick={() => setSaveMovie(movie)} />}
          />
        ))}
      </div>
      {saveMovie ? (
        <SaveToCollection
          movie={saveMovie}
          variant="controlled"
          open
          onOpenChange={(open) => {
            if (!open) setSaveMovie(null);
          }}
        />
      ) : null}
    </section>
  );
}
