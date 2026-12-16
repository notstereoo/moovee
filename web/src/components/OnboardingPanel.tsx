"use client";

import { useCallback, useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { DEMO_MODE } from "@/lib/demo";
import { posterUrl, profileUrl, yearOf } from "@/lib/media";
import {
  completeOnboarding,
  favoritesLimit,
  loadCurrentFavorites,
  type FavoritePersonSeed,
  type FavoriteTitleSeed,
} from "@/lib/recommendations";
import { createClient } from "@/lib/supabase/client";
import { discover, popularPeople, search, searchPeople } from "@/lib/tmdb";
import type { Movie, Person } from "@/lib/types";
import { toast } from "./Toast";

type Step = "movies" | "actors";

export function OnboardingPanel({ editing = false }: { editing?: boolean }) {
  const router = useRouter();
  const limit = favoritesLimit();
  const [step, setStep] = useState<Step>("movies");
  const [query, setQuery] = useState("");
  const [movies, setMovies] = useState<Movie[]>([]);
  const [actors, setActors] = useState<Person[]>([]);
  const [movieResults, setMovieResults] = useState<Movie[]>([]);
  const [actorResults, setActorResults] = useState<Person[]>([]);
  const [busy, setBusy] = useState(false);
  const [loading, setLoading] = useState(true);
  const [skipped, setSkipped] = useState<Set<Step>>(new Set());

  useEffect(() => {
    let cancelled = false;
    (async () => {
      if (DEMO_MODE) {
        setLoading(false);
        return;
      }
      if (editing) {
        try {
          const supabase = createClient();
          const {
            data: { session },
          } = await supabase.auth.getSession();
          if (!session?.user) {
            router.replace("/login");
            return;
          }
          const current = await loadCurrentFavorites(supabase, session.user.id);
          if (cancelled) return;
          setMovies(
            current.movies.map((m) => ({
              id: m.tmdb_id,
              title: m.title,
              overview: null,
              posterPath: m.poster_path,
              backdropPath: null,
              releaseDate: m.year,
              voteAverage: null,
              runtime: null,
              genres: null,
            })),
          );
          setActors(
            current.actors.map((a) => ({
              id: a.person_id,
              name: a.name,
              biography: null,
              profilePath: a.profile_path,
              knownForDepartment: "Acting",
              birthday: null,
              placeOfBirth: null,
            })),
          );
        } catch (err) {
          toast(err instanceof Error ? err.message : "Could not load favorites");
        }
      }
      if (!cancelled) setLoading(false);
    })();
    return () => {
      cancelled = true;
    };
  }, [editing, router]);

  const runSearch = useCallback(async (current: Step, text: string) => {
    try {
      if (current === "movies") {
        const page = text
          ? await search(text, 1, false)
          : await discover({ series: false, page: 1, sort: "popularity.desc", "vote_count.gte": 3000 });
        setMovieResults(page.results.filter((m) => m.id > 0).slice(0, 30));
      } else {
        const page = text ? await searchPeople(text, 1) : await popularPeople(1);
        setActorResults(
          page.results.filter((p) => (p.knownForDepartment ?? "Acting") === "Acting").slice(0, 30),
        );
      }
    } catch {
      if (current === "movies") setMovieResults([]);
      else setActorResults([]);
    }
  }, []);

  useEffect(() => {
    if (loading) return;
    const handle = window.setTimeout(() => {
      void runSearch(step, query.trim());
    }, 250);
    return () => window.clearTimeout(handle);
  }, [loading, step, query, runSearch]);

  function toggleMovie(movie: Movie) {
    setMovies((prev) => {
      if (prev.some((m) => m.id === movie.id)) return prev.filter((m) => m.id !== movie.id);
      if (prev.length >= limit) {
        toast(`You can pick up to ${limit}`);
        return prev;
      }
      return [...prev, movie];
    });
  }

  function toggleActor(person: Person) {
    setActors((prev) => {
      if (prev.some((a) => a.id === person.id)) return prev.filter((a) => a.id !== person.id);
      if (prev.length >= limit) {
        toast(`You can pick up to ${limit}`);
        return prev;
      }
      return [...prev, person];
    });
  }

  async function finish(finalSkipped: Set<Step>) {
    if (DEMO_MODE) {
      toast("Preview only");
      router.replace("/home");
      return;
    }
    setBusy(true);
    try {
      const supabase = createClient();
      const movieSeeds: FavoriteTitleSeed[] | null = finalSkipped.has("movies")
        ? null
        : movies.map((m) => ({
            tmdb_id: Math.abs(m.id),
            title: m.title,
            year: yearOf(m),
            poster_path: m.posterPath,
          }));
      const actorSeeds: FavoritePersonSeed[] | null = finalSkipped.has("actors")
        ? null
        : actors.map((a) => ({
            person_id: a.id,
            name: a.name,
            profile_path: a.profilePath,
          }));
      const bothSkipped = finalSkipped.has("movies") && finalSkipped.has("actors");
      const emptyBoth =
        (movieSeeds == null || movieSeeds.length === 0) &&
        (actorSeeds == null || actorSeeds.length === 0);
      await completeOnboarding(supabase, {
        status: bothSkipped || emptyBoth ? "skipped" : "completed",
        movies: movieSeeds,
        actors: actorSeeds,
      });
      router.replace(editing ? "/settings" : "/home");
      router.refresh();
    } catch (err) {
      toast(err instanceof Error ? err.message : "Could not save");
      setBusy(false);
    }
  }

  async function advance(skipping: boolean) {
    const nextSkipped = new Set(skipped);
    if (skipping) nextSkipped.add(step);
    else nextSkipped.delete(step);
    setSkipped(nextSkipped);

    if (step === "movies") {
      setStep("actors");
      setQuery("");
      return;
    }
    await finish(nextSkipped);
  }

  const selectedCount = step === "movies" ? movies.length : actors.length;

  if (loading) {
    return (
      <div className="shell onboarding-page">
        <p className="settings-note">Loading…</p>
      </div>
    );
  }

  return (
    <div className="shell onboarding-page">
      <header className="onboarding-head">
        <h1 className="page-title">{editing ? "Your taste" : "Tell us what you like"}</h1>
        <p className="settings-note">
          Up to {limit}. It shapes your recommendations — and it&apos;s optional.
        </p>
        <div className="segmented onboarding-steps">
          <button type="button" className={step === "movies" ? "active" : undefined} disabled>
            Movies
          </button>
          <button type="button" className={step === "actors" ? "active" : undefined} disabled>
            Actors
          </button>
        </div>
        <label className="search-field onboarding-search">
          <input
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder={step === "movies" ? "Search movies" : "Search actors"}
            className="search-input"
            aria-label="Search"
          />
        </label>
        <p className="settings-note">
          {selectedCount}/{limit} selected
        </p>
      </header>

      {step === "movies" ? (
        <div className="onboarding-grid">
          {movieResults.map((movie) => {
            const selected = movies.some((m) => m.id === movie.id);
            const src = posterUrl(movie.posterPath, "w185");
            return (
              <button
                key={movie.id}
                type="button"
                className={`onboarding-tile${selected ? " is-selected" : ""}`}
                onClick={() => toggleMovie(movie)}
              >
                {src ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={src} alt="" />
                ) : (
                  <span className="onboarding-fallback">{movie.title.slice(0, 1)}</span>
                )}
                <span className="onboarding-tile-title">{movie.title}</span>
              </button>
            );
          })}
        </div>
      ) : (
        <div className="onboarding-grid onboarding-grid-people">
          {actorResults.map((person) => {
            const selected = actors.some((a) => a.id === person.id);
            const src = profileUrl(person.profilePath, "w185");
            return (
              <button
                key={person.id}
                type="button"
                className={`onboarding-tile is-person${selected ? " is-selected" : ""}`}
                onClick={() => toggleActor(person)}
              >
                {src ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={src} alt="" />
                ) : (
                  <span className="onboarding-fallback">{person.name.slice(0, 1)}</span>
                )}
                <span className="onboarding-tile-title">{person.name}</span>
              </button>
            );
          })}
        </div>
      )}

      <footer className="onboarding-actions">
        <button type="button" className="settings-btn" disabled={busy} onClick={() => void advance(true)}>
          Skip
        </button>
        <button
          type="button"
          className="btn-create-submit"
          disabled={busy}
          onClick={() => void advance(false)}
        >
          {busy ? "Saving…" : step === "movies" ? "Next" : editing ? "Save" : "Done"}
        </button>
      </footer>
    </div>
  );
}
