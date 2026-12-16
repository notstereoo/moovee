// Общие типы рекомендаций. Без зависимостей: этими файлами пользуются и функция (Deno), и тесты (Node).

export type MediaType = "movie" | "tv";

export interface TitleRef {
  type: MediaType;
  id: number;
}

/** Название так, как оно приходит в списках каталога. */
export interface Summary extends TitleRef {
  title: string;
  posterPath: string | null;
  backdropPath: string | null;
  date: string | null;
  vote: number;
  votes: number;
  popularity: number;
  /** Жанры в «общих» id (см. canonicalGenres). */
  genres: number[];
}

export interface Person {
  id: number;
  name: string;
}

/** Подробности названия: всё, что нужно для профиля вкуса и оценки кандидата. */
export interface Details extends Summary {
  cast: Person[];
  /** Режиссёры фильма или создатели сериала. */
  directors: Person[];
  keywords: number[];
  franchise: number | null;
  recommendations: Summary[];
  similar: Summary[];
}

export interface Filmography {
  acted: Summary[];
  directed: Summary[];
}

/** Всё, что пользователь уже сказал о своих вкусах (из существующих таблиц). */
export interface UserData {
  favorites: TitleRef[];
  /** Фильмы своих подборок, включая «Saved» и «Watched». */
  saved: (TitleRef & { addedAt: string; watched?: boolean })[];
  ratings: (TitleRef & { rating: number })[];
  /** «Не интересно». */
  hidden: (TitleRef & { at?: string })[];
  actors: Person[];
  directors: Person[];
}

export type Mode = "popular" | "blend" | "personal";

export interface TasteProfile {
  genres: Record<string, number>;
  actors: Record<string, number>;
  directors: Record<string, number>;
  keywords: Record<string, number>;
  names: Record<string, string>;
  /** Названия, от которых строятся «похожие», по убыванию веса. */
  seeds: (TitleRef & { weight: number; title: string })[];
  /** Сумма положительных весов и уверенность 0…1: насколько профилю можно доверять. */
  strength: number;
  confidence: number;
  mode: Mode;
  /** Жанры, которые не предлагаем (мультфильмы, семейное, детское без явного интереса). */
  muted: number[];
}

export interface Reason {
  type: "similar" | "actor" | "director" | "genre" | "popular";
  name?: string;
}

/** Строка готового списка. */
export interface Item extends TitleRef {
  title: string;
  posterPath: string | null;
  backdropPath: string | null;
  date: string | null;
  vote: number;
  score: number;
  reason: Reason;
}

export function titleKey(ref: TitleRef): string {
  return `${ref.type}:${ref.id}`;
}
