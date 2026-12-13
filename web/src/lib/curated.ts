import curatedJson from "@/data/curated.json";
import type { Collection, CollectionItem, Movie } from "./types";

type CuratedItem = {
  id: number;
  title: string;
  year?: string | null;
  poster?: string | null;
  rating?: number | null;
  runtime?: number | null;
  genres: string[];
};

type CuratedEntry = {
  id: string;
  kind: string;
  title: string;
  description: string;
  theme: string;
  items: CuratedItem[];
};

export type CuratedCard = {
  collection: Collection;
  posters: (string | null)[];
  count: number;
};

const EDITOR_ID = "novistar";

const entries = (curatedJson as { collections: CuratedEntry[] }).collections;
const byId = new Map(entries.map((e) => [e.id, e]));

/** Горизонтальный rail на Home — больше чем 3, без вертикального стека. */
const HOME_RAIL_KEYS = {
  movie: [
    "movie-horror",
    "movie-scifi",
    "movie-thriller",
    "movie-comedy",
    "movie-animation",
    "movie-romance",
    "movie-crime",
    "movie-fantasy",
  ],
  tv: [
    "tv-crime",
    "tv-scifi",
    "tv-comedy",
    "tv-drama",
    "tv-anime",
    "tv-korean",
    "tv-mystery",
    "tv-family",
  ],
} as const;

export function isCuratedCollectionId(id: string): boolean {
  return byId.has(id);
}

export function getCuratedEntry(id: string): CuratedEntry | null {
  return byId.get(id) ?? null;
}

export function curatedAsCollection(entry: CuratedEntry): Collection {
  return {
    id: entry.id,
    owner_id: EDITOR_ID,
    title: entry.title,
    details: entry.description,
    is_public: true,
    cover_poster_path: entry.items[0]?.poster ?? null,
    theme_id: entry.theme,
    pin_position: 0,
    is_watch_later: false,
    is_watched: false,
    created_at: "2024-01-01T00:00:00.000Z",
  };
}

export function curatedItems(entry: CuratedEntry): CollectionItem[] {
  const series = entry.kind === "tv";
  return entry.items.map((film, i) => ({
    id: `${entry.id}-${film.id}`,
    collection_id: entry.id,
    media_type: series ? "tv" : "movie",
    tmdb_id: Math.abs(film.id),
    position: i,
    media: {
      title: film.title,
      year: film.year ?? null,
      poster_path: film.poster ?? null,
    },
  }));
}

export function curatedMovies(entry: CuratedEntry): Movie[] {
  const series = entry.kind === "tv";
  return entry.items.map((film) => ({
    id: series ? -Math.abs(film.id) : Math.abs(film.id),
    title: film.title,
    overview: null,
    posterPath: film.poster ?? null,
    backdropPath: null,
    releaseDate: film.year ?? null,
    voteAverage: film.rating ?? null,
    runtime: film.runtime ?? null,
    genres: film.genres.map((name, i) => ({ id: i, name })),
  }));
}

function cardsFromKeys(keys: readonly string[]): CuratedCard[] {
  return keys
    .map((key) => {
      const entry = byId.get(key);
      if (!entry) return null;
      return {
        collection: curatedAsCollection(entry),
        posters: entry.items.map((x) => x.poster ?? null),
        count: entry.items.length,
      };
    })
    .filter((c): c is CuratedCard => c != null);
}

export function getHomeCollectionRail(series: boolean): CuratedCard[] {
  return cardsFromKeys(series ? HOME_RAIL_KEYS.tv : HOME_RAIL_KEYS.movie);
}

/** Фильмы из curated-подборки как ряд постеров (без лишнего TMDB). */
export function getCuratedRow(id: string): { title: string; movies: Movie[] } | null {
  const entry = byId.get(id);
  if (!entry) return null;
  return { title: entry.title, movies: curatedMovies(entry).slice(0, 12) };
}

/** Редакционные подборки: название → жанр → фильм → описание. */
export function searchCuratedCollections(query: string): Collection[] {
  const q = query.trim().toLowerCase();
  if (!q) return [];
  const tag = q.startsWith("#") ? q.slice(1) : q;
  const ranked: { rank: number; collection: Collection }[] = [];
  for (const entry of entries) {
    let rank: number | null = null;
    if (entry.title.toLowerCase().includes(q)) rank = 0;
    else if (entry.items.some((item) => item.genres.some((g) => g.toLowerCase().includes(q)))) rank = 1;
    else if (entry.items.some((item) => item.title.toLowerCase().includes(q))) rank = 2;
    else if (tag && entry.description.toLowerCase().includes(tag)) rank = 3;
    if (rank != null) ranked.push({ rank, collection: curatedAsCollection(entry) });
  }
  ranked.sort(
    (a, b) => a.rank - b.rank || a.collection.title.localeCompare(b.collection.title),
  );
  return ranked.map((row) => row.collection);
}

export function allCuratedCollections(series?: boolean): Collection[] {
  return entries
    .filter((e) => (series === undefined ? true : series ? e.kind === "tv" : e.kind === "movie"))
    .map(curatedAsCollection);
}
