import type { MediaType, Movie } from "./types";

/** Как в iOS: сериал хранится с отрицательным id (−tmdb_id). */
export function mediaParts(id: number): { mediaType: MediaType; tmdbId: number } {
  return id < 0
    ? { mediaType: "tv", tmdbId: Math.abs(id) }
    : { mediaType: "movie", tmdbId: id };
}

export function appMediaId(mediaType: MediaType, tmdbId: number): number {
  return mediaType === "tv" ? -tmdbId : tmdbId;
}

export function yearOf(movie: Pick<Movie, "releaseDate">): string | null {
  const d = movie.releaseDate;
  return d && d.length >= 4 ? d.slice(0, 4) : null;
}

export function posterUrl(path: string | null | undefined, size: "w185" | "w342" | "w500" | "w780" = "w342"): string | null {
  if (!path) return null;
  if (path.startsWith("http")) return path;
  return `https://image.tmdb.org/t/p/${size}${path.startsWith("/") ? path : `/${path}`}`;
}

export function backdropUrl(path: string | null | undefined, size: "w780" | "w1280" = "w1280"): string | null {
  if (!path) return null;
  if (path.startsWith("http")) return path;
  return `https://image.tmdb.org/t/p/${size}${path.startsWith("/") ? path : `/${path}`}`;
}

export function profileUrl(
  path: string | null | undefined,
  size: "w185" | "h632" = "w185",
): string | null {
  if (!path) return null;
  if (path.startsWith("http")) return path;
  return `https://image.tmdb.org/t/p/${size}${path.startsWith("/") ? path : `/${path}`}`;
}

/** Публичный URL аватара в бакете `avatars`. */
export function avatarPublicUrl(path: string | null | undefined): string | null {
  if (!path) return null;
  if (path.startsWith("http")) return path;
  const base = process.env.NEXT_PUBLIC_SUPABASE_URL?.replace(/\/$/, "");
  if (!base) return null;
  return `${base}/storage/v1/object/public/avatars/${path.replace(/^\//, "")}`;
}

export function isValidUsername(name: string): boolean {
  return /^[a-z0-9_]{3,20}$/.test(name);
}
