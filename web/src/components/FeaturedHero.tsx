"use client";

import Link from "next/link";
import { Heart, MessageCircle, Star, ThumbsUp } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { backdropUrl, yearOf } from "@/lib/media";
import type { Movie } from "@/lib/types";

const SLIDE_MS = 6500;
const REVIEW_MS = 2800;

type BuzzReview = {
  author: string;
  text: string;
  rating: number;
};

type BuzzReaction = {
  Icon: typeof Heart;
  label: string;
  tone: "pink" | "blue" | "orange" | "green";
};

const AUTHORS = [
  "mira",
  "alex",
  "nova",
  "kai",
  "lena",
  "orin",
  "sofia",
  "den",
];

const REACTION_POOL: BuzzReaction[] = [
  { Icon: Heart, label: "Loved it", tone: "pink" },
  { Icon: ThumbsUp, label: "Must watch", tone: "blue" },
  { Icon: Star, label: "Instant classic", tone: "orange" },
  { Icon: MessageCircle, label: "Talk of the feed", tone: "green" },
];

function hashSeed(input: string): number {
  let h = 0;
  for (let i = 0; i < input.length; i++) h = (h * 31 + input.charCodeAt(i)) >>> 0;
  return h;
}

function pickReview(movie: Movie, slot: number): BuzzReview {
  const seed = hashSeed(`${movie.id}:${slot}:${movie.title}`);
  const author = AUTHORS[seed % AUTHORS.length];
  const rating = 7 + (seed % 30) / 10;
  const base =
    movie.overview?.trim() ||
    `${movie.title} hits hard — rewatch energy and a finale that sticks.`;
  const text =
    base.length > 92
      ? `${base.slice(0, 89).replace(/\s+\S*$/, "")}…`
      : base;
  return { author, text, rating: Math.min(10, Number(rating.toFixed(1))) };
}

function pickReactions(movie: Movie): BuzzReaction[] {
  const seed = hashSeed(`rx:${movie.id}`);
  const a = REACTION_POOL[seed % REACTION_POOL.length];
  const b = REACTION_POOL[(seed + 2) % REACTION_POOL.length];
  return a === b ? [a] : [a, b];
}

export function FeaturedHero({ movies }: { movies: Movie[] }) {
  const slides = useMemo(
    () => movies.filter((m) => m.backdropPath || m.posterPath).slice(0, 5),
    [movies],
  );
  const [index, setIndex] = useState(0);
  const [reviewSlot, setReviewSlot] = useState(0);
  const [paused, setPaused] = useState(false);
  const [reduceMotion, setReduceMotion] = useState(false);

  useEffect(() => {
    const mq = window.matchMedia("(prefers-reduced-motion: reduce)");
    const sync = () => setReduceMotion(mq.matches);
    sync();
    mq.addEventListener("change", sync);
    return () => mq.removeEventListener("change", sync);
  }, []);

  useEffect(() => {
    if (slides.length < 2 || paused || reduceMotion) return;
    const id = window.setInterval(() => {
      setIndex((i) => (i + 1) % slides.length);
      setReviewSlot(0);
    }, SLIDE_MS);
    return () => window.clearInterval(id);
  }, [slides.length, paused, reduceMotion]);

  useEffect(() => {
    if (slides.length === 0 || paused || reduceMotion) return;
    const id = window.setInterval(() => {
      setReviewSlot((s) => s + 1);
    }, REVIEW_MS);
    return () => window.clearInterval(id);
  }, [slides.length, paused, reduceMotion, index]);

  if (slides.length === 0) return null;

  const movie = slides[index] ?? slides[0];
  const year = yearOf(movie);
  const genre = movie.genres?.[0]?.name;
  const review = pickReview(movie, reviewSlot);
  const reactions = pickReactions(movie);
  const progressKey = String(index);

  return (
    <section className="featured">
      <div
        className="featured-card"
        onMouseEnter={() => setPaused(true)}
        onMouseLeave={() => setPaused(false)}
        onFocusCapture={() => setPaused(true)}
        onBlurCapture={(e) => {
          if (!e.currentTarget.contains(e.relatedTarget as Node | null)) {
            setPaused(false);
          }
        }}
      >
        <div className="featured-stage" aria-hidden>
          {slides.map((slide, i) => {
            const near =
              i === index ||
              i === (index + 1) % slides.length ||
              i === (index - 1 + slides.length) % slides.length;
            if (!near) {
              return (
                <div
                  key={slide.id}
                  className={`featured-slide${i === index ? " is-active" : ""}`}
                />
              );
            }
            const url =
              backdropUrl(slide.backdropPath, "w780") ??
              backdropUrl(slide.posterPath, "w780");
            return (
              <div
                key={slide.id}
                className={`featured-slide${i === index ? " is-active" : ""}`}
              >
                {url ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img
                    src={url}
                    alt=""
                    loading={i === index ? "eager" : "lazy"}
                    decoding="async"
                    fetchPriority={i === index ? "high" : "auto"}
                  />
                ) : null}
              </div>
            );
          })}
          <div className="featured-shade" />
        </div>

        <div className="featured-buzz" aria-hidden>
          <div key={`rev-${movie.id}-${reviewSlot}`} className="featured-review">
            <div className="featured-review-top">
              <span className="featured-review-avatar">
                {review.author.slice(0, 1).toUpperCase()}
              </span>
              <span className="featured-review-author">@{review.author}</span>
              <span className="featured-review-rating">
                <Star size={12} strokeWidth={2.4} aria-hidden />
                {review.rating.toFixed(1)}
              </span>
            </div>
            <p className="featured-review-text">{review.text}</p>
          </div>

          <div className="featured-reactions">
            {reactions.map((rx, i) => (
              <span
                key={`${movie.id}-${rx.label}`}
                className={`featured-reaction tone-${rx.tone}`}
                style={{ animationDelay: `${120 + i * 160}ms` }}
              >
                <rx.Icon size={13} strokeWidth={2.4} aria-hidden />
                {rx.label}
              </span>
            ))}
          </div>
        </div>

        <Link
          href={`/title/${movie.id}`}
          className="featured-link"
          aria-label={`${movie.title}${year ? `, ${year}` : ""}`}
        >
          <span className="featured-copy">
            <span className="eyebrow">Recommended</span>
            <span className="featured-title">{movie.title}</span>
            <span className="featured-meta">
              {year ? <span>{year}</span> : null}
              {genre ? <span>{genre}</span> : null}
              {movie.voteAverage ? (
                <span>★ {movie.voteAverage.toFixed(1)}</span>
              ) : null}
            </span>
            {movie.overview ? (
              <span className="featured-blurb">
                {movie.overview.length > 140
                  ? `${movie.overview.slice(0, 137).replace(/\s+\S*$/, "")}…`
                  : movie.overview}
              </span>
            ) : null}
          </span>
        </Link>

        {slides.length > 1 ? (
          <div className="featured-chrome">
            <div className="featured-dots" role="tablist" aria-label="Recommendations">
              {slides.map((slide, i) => (
                <button
                  key={slide.id}
                  type="button"
                  role="tab"
                  aria-selected={i === index}
                  aria-label={`Show ${slide.title}`}
                  className={`featured-dot${i === index ? " is-active" : ""}`}
                  onClick={() => {
                    setIndex(i);
                    setReviewSlot(0);
                  }}
                />
              ))}
            </div>
            {!reduceMotion ? (
              <div key={progressKey} className="featured-progress" data-paused={paused || undefined}>
                <span />
              </div>
            ) : null}
          </div>
        ) : null}

      </div>
    </section>
  );
}
