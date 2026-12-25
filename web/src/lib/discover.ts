/** Discover filter + localStorage taste/seen — зеркало iOS DiscoverFilter / DiscoverViewModel. */

export type DiscoverSort = "popularity" | "rating" | "newest" | "boxOffice";

export type DiscoverFilter = {
  series: boolean;
  genres: number[];
  yearFrom: number | null;
  yearTo: number | null;
  minRating: number;
  minVotes: number;
  minRuntime: number | null;
  maxRuntime: number | null;
  language: string | null;
  withCast: number | null;
  withCastName: string | null;
  maxCertification: string | null;
  sort: DiscoverSort;
};

export const MOVIE_GENRES: { id: number; name: string }[] = [
  { id: 28, name: "Action" },
  { id: 12, name: "Adventure" },
  { id: 16, name: "Animation" },
  { id: 35, name: "Comedy" },
  { id: 80, name: "Crime" },
  { id: 99, name: "Documentary" },
  { id: 18, name: "Drama" },
  { id: 10751, name: "Family" },
  { id: 14, name: "Fantasy" },
  { id: 36, name: "History" },
  { id: 27, name: "Horror" },
  { id: 10402, name: "Music" },
  { id: 9648, name: "Mystery" },
  { id: 10749, name: "Romance" },
  { id: 878, name: "Science Fiction" },
  { id: 53, name: "Thriller" },
  { id: 10752, name: "War" },
  { id: 37, name: "Western" },
];

export const TV_GENRES: { id: number; name: string }[] = [
  { id: 10759, name: "Action & Adventure" },
  { id: 16, name: "Animation" },
  { id: 35, name: "Comedy" },
  { id: 80, name: "Crime" },
  { id: 99, name: "Documentary" },
  { id: 18, name: "Drama" },
  { id: 10751, name: "Family" },
  { id: 10762, name: "Kids" },
  { id: 9648, name: "Mystery" },
  { id: 10764, name: "Reality" },
  { id: 10765, name: "Sci-Fi & Fantasy" },
  { id: 10768, name: "War & Politics" },
  { id: 37, name: "Western" },
];

export const CERTIFICATIONS = ["G", "PG", "PG-13", "R", "NC-17"] as const;

export const LANGUAGES: { code: string; name: string }[] = [
  { code: "en", name: "English" },
  { code: "ko", name: "Korean" },
  { code: "ja", name: "Japanese" },
  { code: "fr", name: "French" },
  { code: "es", name: "Spanish" },
  { code: "de", name: "German" },
  { code: "it", name: "Italian" },
  { code: "hi", name: "Hindi" },
  { code: "zh", name: "Chinese" },
  { code: "ru", name: "Russian" },
  { code: "tr", name: "Turkish" },
];

export function genresFor(series: boolean) {
  return series ? TV_GENRES : MOVIE_GENRES;
}

/** Эмодзи-префикс жанровых чипов — как на iOS DiscoverOptions.genreEmoji. */
export function genreEmoji(id: number): string {
  switch (id) {
    case 28:
    case 10759:
      return "💥";
    case 12:
      return "🧭";
    case 16:
      return "✨";
    case 35:
      return "😂";
    case 80:
      return "🔫";
    case 99:
      return "🎥";
    case 18:
      return "🎭";
    case 10751:
      return "🏠";
    case 14:
    case 10765:
      return "🐉";
    case 36:
      return "📜";
    case 27:
      return "👻";
    case 10402:
      return "🎵";
    case 9648:
      return "🔍";
    case 10749:
      return "💕";
    case 878:
      return "🚀";
    case 53:
      return "😱";
    case 10752:
    case 10768:
      return "⚔️";
    case 37:
      return "🤠";
    case 10762:
      return "🧒";
    case 10764:
      return "📺";
    default:
      return "🎬";
  }
}

export function yearBounds(): { min: number; max: number } {
  const current = new Date().getFullYear();
  return { min: 1950, max: current + 1 };
}

export function formatRuntime(minutes: number | null | undefined): string | null {
  if (minutes == null || minutes <= 0) return null;
  if (minutes >= 60) return `${Math.floor(minutes / 60)}h ${minutes % 60}m`;
  return `${minutes}m`;
}

export const SAVE_STREAK_MILESTONES = new Set([3, 5, 10]);
export const BROWSE_MILESTONES = new Set([10, 25, 50]);

export function streakToast(streak: number): string {
  switch (streak) {
    case 3:
      return "3 in a row — you're cooking";
    case 5:
      return "5 streak! Stack looking good";
    case 10:
      return "10 saves — absolute menace";
    default:
      return "Nice";
  }
}

export function browseToast(count: number): string {
  switch (count) {
    case 10:
      return "10 deep — you're on fire";
    case 25:
      return "25 cards — unstoppable";
    case 50:
      return "50 swipes — legend mode";
    default:
      return "Keep going";
  }
}

export const SAVE_STAMPS = ["HELL YES", "SAVE", "YES!", "LOCKED IN", "KEEP", "SLAY"] as const;
export const SKIP_STAMPS = ["NAH", "SKIP", "NEXT", "PASS", "NOPE", "BYE"] as const;

export function emptyFilter(series = false): DiscoverFilter {
  return {
    series,
    genres: [],
    yearFrom: null,
    yearTo: null,
    minRating: 0,
    minVotes: 0,
    minRuntime: null,
    maxRuntime: null,
    language: null,
    withCast: null,
    withCastName: null,
    maxCertification: null,
    sort: "popularity",
  };
}

export function activeFilterCount(f: DiscoverFilter): number {
  let n = 0;
  if (f.genres.length) n += 1;
  if (f.yearFrom != null || f.yearTo != null) n += 1;
  if (f.minRating > 0) n += 1;
  if (f.sort !== "popularity") n += 1;
  if (f.minRuntime != null || f.maxRuntime != null) n += 1;
  if (f.language) n += 1;
  if (f.withCast != null) n += 1;
  if (f.maxCertification) n += 1;
  return n;
}

export function effectiveFilter(f: DiscoverFilter, topGenreId: number | null): DiscoverFilter {
  const out: DiscoverFilter = { ...f, genres: [...f.genres] };
  out.minVotes = Math.max(out.minVotes, out.series ? 80 : 300);
  if (out.minRating === 0) out.minRating = 5.8;
  if (out.genres.length === 0 && out.withCast == null && topGenreId != null) {
    out.genres = [topGenreId];
  }
  return out;
}

function todayISO(): string {
  return new Date().toISOString().slice(0, 10);
}

export function filterToDiscoverOpts(f: DiscoverFilter): Record<string, string | number | boolean | undefined> {
  const dateKey = f.series ? "first_air_date" : "primary_release_date";
  const opts: Record<string, string | number | boolean | undefined> = {
    series: f.series,
  };

  if (f.genres.length) opts.with_genres = f.genres.join(",");
  if (f.yearFrom != null) opts[`${dateKey}.gte`] = `${f.yearFrom}-01-01`;
  if (f.yearTo != null) opts[`${dateKey}.lte`] = `${f.yearTo}-12-31`;
  if (f.sort === "newest" && f.yearTo == null) opts[`${dateKey}.lte`] = todayISO();

  if (f.minRating > 0) opts["vote_average.gte"] = Number(f.minRating.toFixed(1));

  let votes = f.minVotes;
  if (votes <= 0 && f.sort === "rating") votes = f.series ? 150 : 400;
  if (votes > 0) opts["vote_count.gte"] = votes;

  if (f.minRuntime != null) opts["with_runtime.gte"] = f.minRuntime;
  if (f.maxRuntime != null) opts["with_runtime.lte"] = f.maxRuntime;
  if (f.language) opts.with_original_language = f.language;
  if (!f.series && f.withCast != null) opts.with_cast = f.withCast;
  if (!f.series && f.maxCertification) {
    opts.certification_country = "US";
    opts["certification.lte"] = f.maxCertification;
  }

  const sortMap: Record<DiscoverSort, string> = {
    popularity: "popularity.desc",
    rating: "vote_average.desc",
    newest: `${dateKey}.desc`,
    boxOffice: f.series ? "popularity.desc" : "revenue.desc",
  };
  opts.sort = sortMap[f.sort];
  return opts;
}

function scopeKey(userId: string | null): string {
  return userId ?? "guest";
}

export function loadSeen(userId: string | null): number[] {
  try {
    const raw = localStorage.getItem(`discover.seen.${scopeKey(userId)}`);
    if (!raw) return [];
    const parsed = JSON.parse(raw) as unknown;
    return Array.isArray(parsed) ? parsed.filter((x): x is number => typeof x === "number") : [];
  } catch {
    return [];
  }
}

export function saveSeen(userId: string | null, ids: number[]) {
  try {
    localStorage.setItem(
      `discover.seen.${scopeKey(userId)}`,
      JSON.stringify(ids.slice(-2000)),
    );
  } catch {
    /* ignore */
  }
}

export function markSeen(userId: string | null, id: number) {
  const next = [...loadSeen(userId).filter((x) => x !== id), id];
  saveSeen(userId, next);
  return next;
}

export function unmarkSeen(userId: string | null, id: number) {
  const next = loadSeen(userId).filter((x) => x !== id);
  saveSeen(userId, next);
  return next;
}

export function clearSeen(userId: string | null) {
  try {
    localStorage.removeItem(`discover.seen.${scopeKey(userId)}`);
  } catch {
    /* ignore */
  }
}

export function loadTaste(userId: string | null): Record<string, number> {
  try {
    const raw = localStorage.getItem(`discover.taste.${scopeKey(userId)}`);
    if (!raw) return {};
    const parsed = JSON.parse(raw) as unknown;
    return parsed && typeof parsed === "object" ? (parsed as Record<string, number>) : {};
  } catch {
    return {};
  }
}

export function rememberTaste(
  userId: string | null,
  genres: { id: number; name: string }[] | null | undefined,
) {
  if (!genres?.length) return;
  const taste = loadTaste(userId);
  for (const g of genres) {
    taste[String(g.id)] = (taste[String(g.id)] ?? 0) + 1;
  }
  try {
    localStorage.setItem(`discover.taste.${scopeKey(userId)}`, JSON.stringify(taste));
  } catch {
    /* ignore */
  }
}

export function topTasteGenre(userId: string | null): number | null {
  const taste = loadTaste(userId);
  let best: string | null = null;
  let bestCount = 0;
  for (const [id, count] of Object.entries(taste)) {
    if (count > bestCount) {
      best = id;
      bestCount = count;
    }
  }
  return best != null ? Number(best) : null;
}

const AGE_BY_CODE: Record<string, number> = {
  G: 0, "TV-G": 0, "TV-Y": 0, U: 0,
  PG: 6, "TV-PG": 6, "TV-Y7": 6,
  "PG-13": 12, "12A": 12,
  "TV-14": 14,
  R: 16, M: 16,
  "NC-17": 18, "TV-MA": 18, X: 18,
};

/** Age rating as a number ("12+") instead of country letter codes. */
export function formatCertification(raw: string | null | undefined): string | null {
  const code = raw?.trim().toUpperCase();
  if (!code) return null;
  if (code in AGE_BY_CODE) return `${AGE_BY_CODE[code]}+`;
  const digits = code.replace(/\D/g, "");
  const age = digits ? Number(digits) : NaN;
  return age >= 0 && age <= 21 ? `${age}+` : null;
}
