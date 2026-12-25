"use client";

import { useEffect, useState } from "react";
import {
  CERTIFICATIONS,
  emptyFilter,
  formatCertification,
  genreEmoji,
  genresFor,
  LANGUAGES,
  yearBounds,
  type DiscoverFilter,
} from "@/lib/discover";
import { searchPeople } from "@/lib/tmdb";
import type { Person } from "@/lib/types";

export function DiscoverTunePanel({
  filter,
  onApply,
  onReset,
  embedded = false,
  applyLabel = "Apply ✨",
  bigTypeTabs = false,
}: {
  filter: DiscoverFilter;
  onApply: (f: DiscoverFilter) => void;
  onReset?: () => void;
  /** В sheet — без собственного заголовка Apply-footer уже внутри. */
  embedded?: boolean;
  applyLabel?: string;
  /** «Movies / Series» двумя крупными кнопками, как вкладки в настройках комнаты. */
  bigTypeTabs?: boolean;
}) {
  const bounds = yearBounds();
  const [draft, setDraft] = useState<DiscoverFilter>(() => hydrate(filter, bounds));
  const [castQuery, setCastQuery] = useState(filter.withCastName ?? "");
  const [castHits, setCastHits] = useState<Person[]>([]);
  const [actorName, setActorName] = useState(filter.withCastName);

  useEffect(() => {
    setDraft(hydrate(filter, bounds));
    setCastQuery(filter.withCastName ?? "");
    setActorName(filter.withCastName);
  }, [filter, bounds.min, bounds.max]);

  useEffect(() => {
    if (draft.series || castQuery.trim().length < 2 || actorName) {
      setCastHits([]);
      return;
    }
    const t = window.setTimeout(() => {
      void searchPeople(castQuery.trim(), 1).then((r) => setCastHits(r.results.slice(0, 5)));
    }, 300);
    return () => window.clearTimeout(t);
  }, [castQuery, draft.series, actorName]);

  const genres = genresFor(draft.series);
  const lengthIndex =
    draft.maxRuntime === 90 ? 1 : draft.maxRuntime === 120 ? 2 : draft.maxRuntime === 180 ? 3 : 0;
  const starCount = draft.minRating <= 0 ? 0 : Math.round(draft.minRating);

  function applyLength(index: number) {
    setDraft((d) => ({
      ...d,
      minRuntime: null,
      maxRuntime: index === 1 ? 90 : index === 2 ? 120 : index === 3 ? 180 : null,
    }));
  }

  function reset() {
    const next = emptyFilter(draft.series);
    next.yearFrom = bounds.min;
    next.yearTo = bounds.max;
    setDraft(next);
    setCastQuery("");
    setActorName(null);
    onReset?.();
  }

  function apply() {
    const next = { ...draft, genres: [...draft.genres] };
    if (next.yearFrom === bounds.min && next.yearTo === bounds.max) {
      next.yearFrom = null;
      next.yearTo = null;
    }
    onApply(next);
  }

  return (
    <div className={`discover-tune${embedded ? " is-embedded" : ""}`}>
      {!embedded ? (
        <div className="discover-tune-head">
          <h2>Tune it</h2>
          <button type="button" className="discover-tune-reset" onClick={reset}>
            Reset
          </button>
        </div>
      ) : null}

      <div className="discover-tune-body">
        <div className={bigTypeTabs ? "room-tabs" : "segmented w-full"}>
          <button
            type="button"
            className={!draft.series && !bigTypeTabs ? "active" : undefined}
            aria-pressed={!draft.series}
            onClick={() => {
              const next = emptyFilter(false);
              next.yearFrom = bounds.min;
              next.yearTo = bounds.max;
              setDraft(next);
              setActorName(null);
              setCastQuery("");
            }}
          >
            Movies
          </button>
          <button
            type="button"
            className={draft.series && !bigTypeTabs ? "active" : undefined}
            aria-pressed={draft.series}
            onClick={() => {
              const next = emptyFilter(true);
              next.yearFrom = bounds.min;
              next.yearTo = bounds.max;
              setDraft(next);
              setActorName(null);
              setCastQuery("");
            }}
          >
            Series
          </button>
        </div>

        <section>
          <h3 className="discover-filter-label">Genres</h3>
          <div className="discover-genre-cloud is-compact">
            {genres.map((g) => {
              const on = draft.genres.includes(g.id);
              return (
                <button
                  key={g.id}
                  type="button"
                  className={`discover-genre-pill${on ? " is-on" : ""}`}
                  onClick={() =>
                    setDraft((d) => ({
                      ...d,
                      genres: on ? d.genres.filter((x) => x !== g.id) : [...d.genres, g.id],
                    }))
                  }
                >
                  <span aria-hidden>{genreEmoji(g.id)}</span>
                  <span>{g.name}</span>
                </button>
              );
            })}
          </div>
        </section>

        <section>
          <h3 className="discover-filter-label">Era</h3>
          <YearRangeSlider
            from={draft.yearFrom ?? bounds.min}
            to={draft.yearTo ?? bounds.max}
            min={bounds.min}
            max={bounds.max}
            onChange={(from, to) => setDraft((d) => ({ ...d, yearFrom: from, yearTo: to }))}
          />
        </section>

        <section>
          <h3 className="discover-filter-label">Minimum rating</h3>
          <div className="discover-stars">
            {Array.from({ length: 10 }, (_, i) => i + 1).map((i) => (
              <button
                key={i}
                type="button"
                className={i <= starCount ? "is-on" : undefined}
                aria-label={`${i} stars`}
                onClick={() =>
                  setDraft((d) => ({
                    ...d,
                    minRating: d.minRating === i ? 0 : i,
                  }))
                }
              >
                ★
              </button>
            ))}
          </div>
          <p className="discover-filter-hint">
            {starCount === 0 ? "Any rating" : `${starCount}+ and up`}
          </p>
        </section>

        <section>
          <h3 className="discover-filter-label">Length</h3>
          <p className="discover-length-value">
            {["Any length", "Under 90 min", "Under 2 hours", "Under 3 hours"][lengthIndex]}
          </p>
          <input
            type="range"
            min={0}
            max={3}
            step={1}
            value={lengthIndex}
            onChange={(e) => applyLength(Number(e.target.value))}
            className="discover-range"
          />
          <div className="discover-range-labels">
            <span>Any</span>
            <span>90m</span>
            <span>2h</span>
            <span>3h</span>
          </div>
        </section>

        <section>
          <h3 className="discover-filter-label">Language</h3>
          <div className="discover-lang-row">
            <button
              type="button"
              className={`discover-snack${!draft.language ? " is-on" : ""}`}
              onClick={() => setDraft((d) => ({ ...d, language: null }))}
            >
              Any
            </button>
            {LANGUAGES.map((l) => (
              <button
                key={l.code}
                type="button"
                className={`discover-snack${draft.language === l.code ? " is-on" : ""}`}
                onClick={() => setDraft((d) => ({ ...d, language: l.code }))}
              >
                {l.name}
              </button>
            ))}
          </div>
        </section>

        {!draft.series ? (
          <>
            <section>
              <h3 className="discover-filter-label">Age rating</h3>
              <div className="discover-lang-row">
                <button
                  type="button"
                  className={`discover-snack${!draft.maxCertification ? " is-on" : ""}`}
                  onClick={() => setDraft((d) => ({ ...d, maxCertification: null }))}
                >
                  Any
                </button>
                {CERTIFICATIONS.map((c) => (
                  <button
                    key={c}
                    type="button"
                    className={`discover-snack${draft.maxCertification === c ? " is-on" : ""}`}
                    onClick={() => setDraft((d) => ({ ...d, maxCertification: c }))}
                  >
                    {formatCertification(c)}
                  </button>
                ))}
              </div>
            </section>

            <section>
              <h3 className="discover-filter-label">Actor</h3>
              {actorName ? (
                <div className="discover-actor-selected">
                  <div>
                    <p className="discover-filter-hint">Selected</p>
                    <strong>{actorName}</strong>
                  </div>
                  <button
                    type="button"
                    className="sheet-link"
                    onClick={() => {
                      setActorName(null);
                      setCastQuery("");
                      setDraft((d) => ({ ...d, withCast: null, withCastName: null }));
                    }}
                  >
                    Clear
                  </button>
                </div>
              ) : (
                <>
                  <input
                    className="field"
                    value={castQuery}
                    placeholder="Search actors…"
                    onChange={(e) => setCastQuery(e.target.value)}
                  />
                  {castHits.length > 0 ? (
                    <ul className="discover-actor-hits">
                      {castHits.map((p) => (
                        <li key={p.id}>
                          <button
                            type="button"
                            onClick={() => {
                              setDraft((d) => ({
                                ...d,
                                withCast: p.id,
                                withCastName: p.name,
                              }));
                              setActorName(p.name);
                              setCastQuery("");
                              setCastHits([]);
                            }}
                          >
                            {p.name}
                          </button>
                        </li>
                      ))}
                    </ul>
                  ) : null}
                </>
              )}
            </section>
          </>
        ) : null}
      </div>

      <div className="discover-tune-foot">
        {embedded ? (
          <button type="button" className="discover-tune-reset" onClick={reset}>
            Reset
          </button>
        ) : null}
        <button type="button" className="discover-cta discover-tune-apply" onClick={apply}>
          {applyLabel}
        </button>
      </div>
    </div>
  );
}

function hydrate(filter: DiscoverFilter, bounds: { min: number; max: number }): DiscoverFilter {
  return {
    ...filter,
    genres: [...filter.genres],
    yearFrom: filter.yearFrom ?? bounds.min,
    yearTo: filter.yearTo ?? bounds.max,
  };
}

function YearRangeSlider({
  from,
  to,
  min,
  max,
  onChange,
}: {
  from: number;
  to: number;
  min: number;
  max: number;
  onChange: (from: number, to: number) => void;
}) {
  return (
    <div className="discover-year-box">
      <div className="discover-year-inputs">
        <label>
          <span>From</span>
          <input
            type="range"
            min={min}
            max={max}
            value={from}
            onChange={(e) => {
              const v = Number(e.target.value);
              onChange(Math.min(v, to - 1), to);
            }}
          />
        </label>
        <label>
          <span>To</span>
          <input
            type="range"
            min={min}
            max={max}
            value={to}
            onChange={(e) => {
              const v = Number(e.target.value);
              onChange(from, Math.max(v, from + 1));
            }}
          />
        </label>
      </div>
      <div className="discover-year-readout">
        <strong>{from}</strong>
        <span>→</span>
        <strong>{to}</strong>
      </div>
    </div>
  );
}
