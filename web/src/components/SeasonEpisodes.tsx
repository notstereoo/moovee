"use client";

import { useState } from "react";
import { posterUrl } from "@/lib/media";
import { seasonDetails } from "@/lib/season-actions";
import type { Episode, SeasonDetail, SeasonSummary } from "@/lib/types";

function stillUrl(path: string | null): string | null {
  if (!path) return null;
  if (path.startsWith("http")) return path;
  const file = path.startsWith("/") ? path : `/${path}`;
  return `https://image.tmdb.org/t/p/w342${file}`;
}

function EpisodeRow({ episode }: { episode: Episode }) {
  const still = stillUrl(episode.stillPath);
  const meta = [episode.airDate, episode.runtime ? `${episode.runtime} min` : null].filter(Boolean).join(" · ");

  return (
    <article className="episode-row">
      {still ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={still} alt="" className="episode-still" />
      ) : (
        <div className="episode-still episode-still-empty" aria-hidden />
      )}
      <div className="min-w-0 space-y-1">
        <p className="text-sm font-semibold">
          {episode.episodeNumber}. {episode.name}
        </p>
        <p className="flex flex-wrap items-center gap-2 text-xs text-[var(--secondary)]">
          {episode.voteAverage != null && episode.voteAverage > 0 ? (
            <span className="font-semibold text-[var(--orange)]">★ {episode.voteAverage.toFixed(1)}</span>
          ) : null}
          {meta ? <span>{meta}</span> : null}
        </p>
        {episode.overview ? (
          <p className="line-clamp-4 text-xs leading-5 text-[var(--secondary)]">{episode.overview}</p>
        ) : null}
      </div>
    </article>
  );
}

export function SeasonEpisodes({ tvId, seasons }: { tvId: number; seasons: SeasonSummary[] }) {
  const ordered = [...seasons].sort((a, b) => a.number - b.number);
  const [openNumber, setOpenNumber] = useState<number | null>(null);
  const [cache, setCache] = useState<Record<number, SeasonDetail>>({});
  const [pending, setPending] = useState<number | null>(null);
  const [failed, setFailed] = useState<number | null>(null);

  if (!ordered.length) return null;

  function load(number: number) {
    if (pending === number) return;
    setPending(number);
    setFailed(null);
    seasonDetails(tvId, number)
      .then((detail) => {
        setCache((prev) => ({ ...prev, [number]: detail }));
      })
      .catch(() => {
        setFailed(number);
      })
      .finally(() => {
        setPending((current) => (current === number ? null : current));
      });
  }

  function toggle(season: SeasonSummary) {
    if (openNumber === season.number) {
      setOpenNumber(null);
      return;
    }
    setOpenNumber(season.number);
    if (cache[season.number] || pending === season.number) return;
    load(season.number);
  }

  return (
    <section className="space-y-3">
      <h2 className="text-[17px] font-semibold">Seasons</h2>
      <div className="space-y-2.5">
        {ordered.map((season) => {
          const open = openNumber === season.number;
          const poster = posterUrl(season.posterPath, "w185");
          const year = season.airDate && season.airDate.length >= 4 ? season.airDate.slice(0, 4) : null;
          const meta = [year, `${season.episodeCount} episodes`].filter(Boolean).join(" · ");
          const detail = cache[season.number];
          return (
            <div key={season.number} className="season-card">
              <button
                type="button"
                className="season-toggle"
                aria-expanded={open}
                onClick={() => toggle(season)}
              >
                {poster ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={poster} alt="" className="season-poster" />
                ) : (
                  <span className="season-poster" aria-hidden />
                )}
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-sm font-semibold">{season.name}</span>
                  <span className="mt-0.5 block truncate text-xs text-[var(--secondary)]">{meta}</span>
                </span>
                {season.voteAverage != null && season.voteAverage > 0 ? (
                  <span className="shrink-0 text-xs font-semibold text-[var(--orange)]">
                    ★ {season.voteAverage.toFixed(1)}
                  </span>
                ) : null}
                <span className={`season-chevron${open ? " is-open" : ""}`} aria-hidden>
                  ›
                </span>
              </button>
              {open ? (
                <div className="season-body">
                  {season.overview ? (
                    <p className="text-sm leading-5 text-[var(--secondary)]">{season.overview}</p>
                  ) : null}
                  {pending === season.number && !detail ? (
                    <p className="text-sm text-[var(--secondary)]">Loading episodes…</p>
                  ) : null}
                  {failed === season.number && !detail ? (
                    <button type="button" className="text-sm font-semibold" onClick={() => load(season.number)}>
                      Could not load episodes. Retry
                    </button>
                  ) : null}
                  {detail && detail.episodes.length === 0 ? (
                    <p className="text-sm text-[var(--secondary)]">No episodes yet.</p>
                  ) : null}
                  {detail?.episodes.map((episode) => (
                    <EpisodeRow key={episode.id} episode={episode} />
                  ))}
                </div>
              ) : null}
            </div>
          );
        })}
      </div>
    </section>
  );
}
