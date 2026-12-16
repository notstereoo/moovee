"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { FormEvent, useEffect, useRef, useState } from "react";
import { Poster } from "@/components/Poster";
import { searchPublicCollections } from "@/lib/collections";
import { searchCuratedCollections } from "@/lib/curated";
import { DEMO_MODE, demoProfile } from "@/lib/demo";
import { avatarPublicUrl, posterUrl, profileUrl, yearOf } from "@/lib/media";
import {
  clearRecentSearches,
  fetchRecentSearches,
  makeRecentSearch,
  mergeRecentSearches,
  readLocalRecentSearches,
  upsertRecentSearch,
  writeLocalRecentSearches,
  type RecentSearch,
} from "@/lib/searchHistory";
import { searchProfiles } from "@/lib/social";
import { createClient } from "@/lib/supabase/client";
import { search, searchPeople } from "@/lib/tmdb";
import type { Collection, Movie, Person, Profile } from "@/lib/types";
import { toast } from "./Toast";

export type SearchScope = "movies" | "series" | "people" | "collections" | "users";

const SCOPES: { id: SearchScope; label: string }[] = [
  { id: "movies", label: "Movies" },
  { id: "series", label: "Series" },
  { id: "people", label: "People" },
  { id: "collections", label: "Collections" },
  { id: "users", label: "Users" },
];

function hrefFor(q: string, scope: SearchScope) {
  const qs = new URLSearchParams();
  const trimmed = q.trim();
  if (trimmed) qs.set("q", trimmed);
  if (scope !== "movies") qs.set("scope", scope);
  const search = qs.toString();
  return search ? `/search?${search}` : "/search";
}

function placeholderFor(scope: SearchScope) {
  switch (scope) {
    case "series":
      return "Series title";
    case "people":
      return "Actor, or @username";
    case "collections":
      return "Title, genre, film or tag";
    case "users":
      return "@username";
    default:
      return "Movie title";
  }
}

function recentHref(item: RecentSearch): string | null {
  if (item.kind === "title") return `/title/${item.number}`;
  if (item.kind === "person") return `/person/${item.number}`;
  if (item.detail) return `/u/${item.detail}`;
  return null;
}

function recentDetail(item: RecentSearch): string | null {
  if (item.kind === "user") return item.detail ? `@${item.detail}` : null;
  return item.detail;
}

function recentImage(item: RecentSearch): { src: string | null; round: boolean } {
  if (item.kind === "title") return { src: posterUrl(item.imagePath, "w185"), round: false };
  if (item.kind === "person") return { src: profileUrl(item.imagePath), round: true };
  return { src: avatarPublicUrl(item.imagePath), round: true };
}

export function SearchPanel({
  query = "",
  scope: initialScope = "movies",
}: {
  query?: string;
  scope?: SearchScope;
}) {
  const router = useRouter();
  const [draft, setDraft] = useState(query);
  const [scope, setScope] = useState<SearchScope>(initialScope);
  const [recents, setRecents] = useState<RecentSearch[]>([]);
  const [historyReady, setHistoryReady] = useState(false);
  const [movies, setMovies] = useState<Movie[]>([]);
  const [people, setPeople] = useState<Person[]>([]);
  const [users, setUsers] = useState<Profile[]>([]);
  const [collections, setCollections] = useState<Collection[]>([]);
  const [phase, setPhase] = useState<"idle" | "loading" | "ready" | "error">("idle");
  const [error, setError] = useState<string | null>(null);
  const userIdRef = useRef<string | null>(null);
  const [userId, setUserId] = useState<string | null>(null);
  const [trackedQuery, setTrackedQuery] = useState(query);
  const [trackedScope, setTrackedScope] = useState(initialScope);

  if (query !== trackedQuery) {
    setTrackedQuery(query);
    setDraft(query);
  }
  if (initialScope !== trackedScope) {
    setTrackedScope(initialScope);
    setScope(initialScope);
  }

  useEffect(() => {
    let cancelled = false;
    (async () => {
      const uid = DEMO_MODE ? demoProfile.id : await currentUserId();
      if (cancelled) return;
      userIdRef.current = uid;
      setUserId(uid);
      const local = readLocalRecentSearches(uid);
      setRecents(local);
      if (uid && !DEMO_MODE) {
        try {
          const supabase = createClient();
          const remote = await fetchRecentSearches(supabase);
          if (cancelled) return;
          const merged = mergeRecentSearches(remote, local);
          setRecents(merged);
          // Sync missing local→remote in background; don't block search UI.
          const remoteIds = new Set(remote.map((item) => item.id));
          const missing = merged.filter((item) => !remoteIds.has(item.id)).slice(0, 8);
          if (missing.length) {
            void Promise.all(
              missing.map((item) => upsertRecentSearch(supabase, uid, item).catch(() => {})),
            );
          }
        } catch {
          /* local fallback */
        }
      }
      if (!cancelled) setHistoryReady(true);
    })();
    return () => {
      cancelled = true;
    };
  }, []);

  useEffect(() => {
    if (!historyReady) return;
    writeLocalRecentSearches(userIdRef.current, recents);
  }, [historyReady, recents]);

  const trimmed = draft.trim();
  const effective: SearchScope = trimmed.startsWith("@") ? "users" : scope;

  useEffect(() => {
    const q = draft.trim();
    const mode: SearchScope = q.startsWith("@") ? "users" : scope;
    const bare = q.replace(/^@+/, "").trim();
    const short = mode === "users" ? bare.length < 1 : q.length < 2;
    let cancelled = false;

    const timer = window.setTimeout(() => {
      if (cancelled) return;
      if (!q || short) {
        setPhase("idle");
        setError(null);
        setMovies([]);
        setPeople([]);
        setUsers([]);
        setCollections([]);
        return;
      }
      setPhase("loading");
      setError(null);
      void (async () => {
        try {
          if (mode === "movies" || mode === "series") {
            const page = await search(q, 1, mode === "series");
            if (!cancelled) {
              setMovies(page.results);
              setPeople([]);
              setUsers([]);
              setCollections([]);
            }
          } else if (mode === "people") {
            const page = await searchPeople(q, 1);
            if (!cancelled) {
              setPeople(page.results.slice(0, 24));
              setMovies([]);
              setUsers([]);
              setCollections([]);
            }
          } else if (mode === "users") {
            const found = await findUsers(bare);
            if (!cancelled) {
              setUsers(found.filter((p) => p.id !== userIdRef.current));
              setMovies([]);
              setPeople([]);
              setCollections([]);
            }
          } else {
            const found = await findCollections(q);
            if (!cancelled) {
              setCollections(found);
              setMovies([]);
              setPeople([]);
              setUsers([]);
            }
          }
          if (!cancelled) setPhase("ready");
        } catch (err) {
          if (cancelled) return;
          setPhase("error");
          setError(err instanceof Error ? err.message : "Search failed");
        }
      })();
    }, short || !q ? 0 : 320);

    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [draft, scope, userId]);

  function commitUrl(nextDraft: string, nextScope: SearchScope) {
    router.replace(hrefFor(nextDraft, nextScope), { scroll: false });
  }

  function onSubmit(e: FormEvent) {
    e.preventDefault();
    commitUrl(draft, scope);
  }

  function selectScope(next: SearchScope) {
    const q = draft.trim();
    const mode: SearchScope = q.startsWith("@") ? "users" : next;
    const bare = q.replace(/^@+/, "").trim();
    const short = mode === "users" ? bare.length < 1 : q.length < 2;
    setScope(next);
    setMovies([]);
    setPeople([]);
    setUsers([]);
    setCollections([]);
    setPhase(!q || short ? "idle" : "loading");
    commitUrl(draft, next);
  }

  async function remember(input: Parameters<typeof makeRecentSearch>[0]) {
    const item = makeRecentSearch({ ...input, at: new Date().toISOString() });
    const uid = userIdRef.current;
    setRecents((prev) => mergeRecentSearches([item], prev));
    if (!uid || DEMO_MODE) return;
    try {
      await upsertRecentSearch(createClient(), uid, item);
    } catch {
      /* local copy stays */
    }
  }

  async function clearHistory() {
    setRecents([]);
    const uid = userIdRef.current;
    if (!uid || DEMO_MODE) return;
    try {
      await clearRecentSearches(createClient(), uid);
    } catch {
      toast("Could not clear history");
    }
  }

  const showHistory = trimmed.length === 0;
  const userBare = trimmed.replace(/^@+/, "").trim();
  const tooShort =
    !showHistory && (effective === "users" ? userBare.length < 1 : trimmed.length < 2);

  let resultCount = 0;
  if (effective === "movies" || effective === "series") resultCount = movies.length;
  else if (effective === "people") resultCount = people.length;
  else if (effective === "users") resultCount = users.length;
  else resultCount = collections.length;

  return (
    <div className="search-page">
      <header className="home-top soft-top">
        <div className="shell search-title-row">
          <h1 className="page-title">Search</h1>
        </div>
        <form onSubmit={onSubmit} className="shell home-search">
          <label className="search-field">
            <span className="search-ico" aria-hidden>
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2">
                <circle cx="11" cy="11" r="6.5" />
                <path d="M16.5 16.5 20 20" strokeLinecap="round" />
              </svg>
            </span>
            <input
              value={draft}
              onChange={(e) => setDraft(e.target.value)}
              placeholder={placeholderFor(effective === "users" && trimmed.startsWith("@") ? "users" : scope)}
              className="search-input"
              aria-label="Search"
              enterKeyHint="search"
            />
            {draft ? (
              <button
                type="button"
                className="search-clear"
                aria-label="Clear query"
                onClick={() => setDraft("")}
              >
                ×
              </button>
            ) : null}
          </label>
        </form>
        <div className="shell search-scopes-wrap">
          <div className="segmented search-scopes" role="tablist" aria-label="Search scope">
            {SCOPES.map((item) => (
              <button
                key={item.id}
                type="button"
                role="tab"
                aria-selected={scope === item.id}
                className={scope === item.id ? "active" : undefined}
                onClick={() => selectScope(item.id)}
              >
                {item.label}
              </button>
            ))}
          </div>
        </div>
      </header>

      <div className="shell search-body">
        {showHistory ? (
          recents.length === 0 ? (
            <p className="empty">Movies, series, and people you open from search will appear here.</p>
          ) : (
            <section>
              <div className="search-head-row">
                <h2>Recent</h2>
                <button type="button" className="sheet-link search-clear-history" onClick={() => void clearHistory()}>
                  Clear
                </button>
              </div>
              {recents.map((item) => {
                const href = recentHref(item);
                if (!href) return null;
                const image = recentImage(item);
                return (
                  <SearchHit
                    key={item.id}
                    href={href}
                    title={item.name}
                    detail={recentDetail(item)}
                    image={image.src}
                    round={image.round}
                    onOpen={() => void remember(item)}
                  />
                );
              })}
            </section>
          )
        ) : (
          <>
            {trimmed.startsWith("@") && scope !== "users" ? (
              <p className="search-status">Users matching {trimmed}</p>
            ) : null}
            {tooShort ? (
              <p className="empty">
                {effective === "users" ? "Type a username after @." : "Type at least 2 characters."}
              </p>
            ) : null}
            {phase === "loading" && !tooShort ? <p className="search-status">Searching…</p> : null}
            {phase === "error" && !tooShort ? <p className="empty">{error ?? "Search failed"}</p> : null}
            {phase === "ready" && !tooShort && resultCount === 0 ? <p className="empty">Nothing found</p> : null}

            {!tooShort && (effective === "movies" || effective === "series") && movies.length > 0 ? (
              <div className="search-grid">
                {movies.map((movie) => (
                  <div
                    key={movie.id}
                    onClick={() =>
                      void remember({
                        kind: "title",
                        number: movie.id,
                        name: movie.title,
                        detail: yearOf(movie),
                        imagePath: movie.posterPath,
                      })
                    }
                  >
                    <Poster movie={movie} wide />
                  </div>
                ))}
              </div>
            ) : null}

            {!tooShort && effective === "people" && people.length > 0
              ? people.map((person) => (
                  <SearchHit
                    key={person.id}
                    href={`/person/${person.id}`}
                    title={person.name}
                    detail={person.knownForDepartment}
                    image={profileUrl(person.profilePath)}
                    round
                    onOpen={() =>
                      void remember({
                        kind: "person",
                        number: person.id,
                        name: person.name,
                        detail: person.knownForDepartment,
                        imagePath: person.profilePath,
                      })
                    }
                  />
                ))
              : null}

            {!tooShort && effective === "users" && users.length > 0
              ? users.map((profile) => {
                  const name = profile.display_name?.trim() || profile.username;
                  return (
                    <SearchHit
                      key={profile.id}
                      href={`/u/${profile.username}`}
                      title={name}
                      detail={`@${profile.username}`}
                      image={avatarPublicUrl(profile.avatar_path)}
                      round
                      onOpen={() =>
                        void remember({
                          kind: "user",
                          number: 0,
                          userID: profile.id,
                          name,
                          detail: profile.username,
                          imagePath: profile.avatar_path,
                        })
                      }
                    />
                  );
                })
              : null}

            {!tooShort && effective === "collections" && collections.length > 0
              ? collections.map((collection) => (
                  <SearchHit
                    key={collection.id}
                    href={`/collections/${collection.id}`}
                    title={collection.title}
                    detail={collection.details?.trim() || "Public collection"}
                    image={posterUrl(collection.cover_poster_path, "w185")}
                    round={false}
                  />
                ))
              : null}
          </>
        )}
      </div>
    </div>
  );
}

function SearchHit({
  href,
  title,
  detail,
  image,
  round,
  onOpen,
}: {
  href: string;
  title: string;
  detail?: string | null;
  image?: string | null;
  round?: boolean;
  onOpen?: () => void;
}) {
  const thumbClass = round ? "search-hit-thumb is-round" : "search-hit-thumb";
  return (
    <Link href={href} className="search-hit" onClick={onOpen}>
      {image ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img src={image} alt="" className={thumbClass} />
      ) : (
        <span className={`${thumbClass} search-hit-fallback`}>{title.slice(0, 1).toUpperCase()}</span>
      )}
      <span className="search-hit-copy">
        <strong>{title}</strong>
        {detail ? <span>{detail}</span> : null}
      </span>
    </Link>
  );
}

async function currentUserId(): Promise<string | null> {
  try {
    const supabase = createClient();
    const {
      data: { session },
    } = await supabase.auth.getSession();
    return session?.user?.id ?? null;
  } catch {
    return null;
  }
}

async function findUsers(query: string): Promise<Profile[]> {
  if (DEMO_MODE) {
    const needle = query.toLowerCase();
    const name = demoProfile.display_name.toLowerCase();
    return demoProfile.username.includes(needle) || name.includes(needle) ? [demoProfile] : [];
  }
  return searchProfiles(createClient(), query);
}

async function findCollections(query: string): Promise<Collection[]> {
  const curated = searchCuratedCollections(query);
  let community: Collection[] = [];
  if (!DEMO_MODE) {
    community = await searchPublicCollections(createClient(), query).catch(() => []);
  }
  const seen = new Set<string>();
  return [...curated, ...community]
    .filter((collection) => {
      if (seen.has(collection.id)) return false;
      seen.add(collection.id);
      return true;
    })
    .slice(0, 30);
}
