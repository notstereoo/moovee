// Оценка кандидатов и разнообразие выдачи.

import type { Config } from "./config.ts";
import type { Details, Item, Reason, Summary, TasteProfile } from "./types.ts";
import { titleKey } from "./types.ts";

export interface Candidate {
  summary: Summary;
  /** Из каких «любимых» названий каталог предложил это: id названия → сила связи. */
  seeds: Map<string, { title: string; strength: number }>;
  /** Известно из фильмографии, даже если подробности ещё не загружены. */
  actors: Set<number>;
  directors: Set<number>;
  details?: Details;
}

export interface Scored {
  candidate: Candidate;
  score: number;
  reason: Reason;
}

const clamp = (x: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, x));
/** Сумма совпадений с убывающей отдачей: два любимых актёра не вдвое лучше одного. */
const saturate = (x: number) => (x >= 0 ? 1 - Math.exp(-x) : -(1 - Math.exp(x)));

export function addCandidate(
  pool: Map<string, Candidate>,
  summary: Summary,
  link: { seed?: { key: string; title: string; strength: number }; actor?: number; director?: number } = {},
): void {
  const key = titleKey(summary);
  let c = pool.get(key);
  if (!c) {
    c = { summary, seeds: new Map(), actors: new Set(), directors: new Set() };
    pool.set(key, c);
  }
  if (link.seed) {
    const old = c.seeds.get(link.seed.key);
    if (!old || old.strength < link.seed.strength) {
      c.seeds.set(link.seed.key, { title: link.seed.title, strength: link.seed.strength });
    }
  }
  if (link.actor) c.actors.add(link.actor);
  if (link.director) c.directors.add(link.director);
}

export function score(candidate: Candidate, profile: TasteProfile, config: Config, today: Date): Scored {
  const p = config.params;
  const s = candidate.details ?? candidate.summary;

  const genreValues = s.genres.map((g) => profile.genres[g] ?? 0);
  const genre = genreValues.length ? clamp(genreValues.reduce((a, b) => a + b, 0) / genreValues.length, -1, 1) : 0;

  const actorIds = new Set([...candidate.actors, ...(candidate.details?.cast.map((x) => x.id) ?? [])]);
  const directorIds = new Set([...candidate.directors, ...(candidate.details?.directors.map((x) => x.id) ?? [])]);
  const best = (ids: Set<number>, table: Record<string, number>) => {
    let sum = 0;
    let id = 0;
    let top = 0;
    for (const i of ids) {
      const v = table[i] ?? 0;
      sum += v;
      if (v > top) [top, id] = [v, i];
    }
    return { value: saturate(sum * 1.5), id };
  };
  const actor = best(actorIds, profile.actors);
  const director = best(directorIds, profile.directors);
  const keyword = saturate((candidate.details?.keywords ?? []).reduce((sum, k) => sum + (profile.keywords[k] ?? 0), 0));

  const seeds = [...candidate.seeds.values()].sort((a, b) => b.strength - a.strength);
  const similar = saturate(seeds.reduce((sum, x) => sum + x.strength, 0));

  // Байесовская оценка: «10 из 10» по трём голосам не обгоняет проверенное.
  const rating = (s.votes * s.vote + 200 * 6.5) / (s.votes + 200);
  const quality = clamp((rating - 5) / 3.5, 0, 1);
  const popularity = clamp(Math.log10(1 + s.popularity) / 3, 0, 1);
  const age = s.date ? Math.max(0, (today.getTime() - Date.parse(s.date)) / (365 * 86_400_000)) : 30;
  const recency = Math.exp(-age / 4);

  const parts = {
    similar: p.similar * similar,
    actor: p.actor * actor.value,
    director: p.director * director.value,
    genre: p.genre * genre,
    keyword: p.keyword * keyword,
  };
  const personal = parts.similar + parts.actor + parts.director + parts.genre + parts.keyword;
  const generic = p.quality * quality + p.popularity * popularity + p.recency * recency;
  // Чем меньше известно о вкусе, тем больше решают качество и популярность — переход плавный.
  // Отклонённые жанры опускают кандидата в полную силу, даже когда понравившегося ещё нет и уверенность нулевая.
  const aversion = (1 - profile.confidence) * p.genre * Math.min(0, genre);
  const total = profile.confidence * personal + generic * (1 + (1 - profile.confidence)) + aversion;

  // Причину называем только когда совпадение настоящее: общую популярность за вкус не выдаём.
  let reason: Reason = { type: "popular" };
  if (profile.mode !== "popular") {
    const options: [number, Reason | null][] = [
      [parts.similar, seeds[0] ? { type: "similar", name: seeds[0].title } : null],
      [parts.actor, actor.id ? { type: "actor", name: profile.names[`p${actor.id}`] } : null],
      [parts.director, director.id ? { type: "director", name: profile.names[`p${director.id}`] } : null],
      [genre > 0.3 ? parts.genre * 0.5 : 0, { type: "genre" }],
    ];
    const top = options.filter(([v, r]) => r && v > 0.5).sort((a, b) => b[0] - a[0])[0];
    if (top) reason = top[1]!;
  }
  return { candidate, score: total, reason };
}

/** Годится ли кандидат вообще: вышел, с постером, не из уже известного и не «пустышка». */
export function eligible(s: Summary, excluded: Set<string>, config: Config, today: Date, muted: number[] = []): boolean {
  if (s.genres.some((g) => muted.includes(g))) return false;
  if (excluded.has(titleKey(s)) || !s.posterPath || !s.date) return false;
  if (Date.parse(s.date) > today.getTime()) return false;
  // Ток-шоу, новости и реалити — не то, что ищут в рекомендациях.
  if (s.type === "tv" && s.genres.some((g) => g === 10763 || g === 10764 || g === 10767)) return false;
  const minVotes = s.type === "tv" ? config.params.minVotes / 2 : config.params.minVotes;
  return s.votes >= minVotes;
}

/**
 * Жадная перестановка: каждый следующий берётся лучшим с учётом того, что уже стоит выше.
 * Один режиссёр или франшиза — не чаще двух раз в десятке и не больше четырёх раз во всём списке.
 */
export function diversify(scored: Scored[], limit: number): Scored[] {
  const rest = [...scored].sort((a, b) => b.score - a.score);
  const picked: Scored[] = [];
  const directorCount = new Map<number, number>();
  const franchiseCount = new Map<number, number>();

  const genreOf = (x: Scored) => (x.candidate.details ?? x.candidate.summary).genres[0];
  const directorOf = (x: Scored) => x.candidate.details?.directors[0]?.id ?? [...x.candidate.directors][0];
  const franchiseOf = (x: Scored) => x.candidate.details?.franchise ?? undefined;
  const leadOf = (x: Scored) => x.candidate.details?.cast[0]?.id;

  while (picked.length < limit && rest.length) {
    const window = picked.slice(-9);
    let bestIndex = -1;
    let bestValue = -Infinity;
    for (let i = 0; i < rest.length; i++) {
      const item = rest[i];
      // Штрафы только вычитаются: дальше по списку лучше уже не найти.
      if (item.score <= bestValue) break;
      const director = directorOf(item);
      const franchise = franchiseOf(item);
      if (director !== undefined && (directorCount.get(director) ?? 0) >= 4) continue;
      if (franchise !== undefined && (franchiseCount.get(franchise) ?? 0) >= 4) continue;
      const sameDirector = director === undefined ? 0 : window.filter((x) => directorOf(x) === director).length;
      const sameFranchise = franchise === undefined ? 0 : window.filter((x) => franchiseOf(x) === franchise).length;
      let penalty = 0;
      if (sameDirector >= 2 || sameFranchise >= 2) penalty += 100;
      penalty += sameDirector * 0.8 + sameFranchise * 1.5;
      const genre = genreOf(item);
      penalty += picked.slice(-4).filter((x) => genreOf(x) === genre).length * 0.15;
      const lead = leadOf(item);
      if (lead !== undefined) penalty += picked.slice(-6).filter((x) => leadOf(x) === lead).length * 0.2;
      if (item.score - penalty > bestValue) [bestValue, bestIndex] = [item.score - penalty, i];
    }
    if (bestIndex < 0) break;
    const [next] = rest.splice(bestIndex, 1);
    const director = directorOf(next);
    const franchise = franchiseOf(next);
    if (director !== undefined) directorCount.set(director, (directorCount.get(director) ?? 0) + 1);
    if (franchise !== undefined) franchiseCount.set(franchise, (franchiseCount.get(franchise) ?? 0) + 1);
    picked.push(next);
  }
  return picked;
}

export function toItem(x: Scored): Item {
  const s = x.candidate.summary;
  return {
    type: s.type,
    id: s.id,
    title: s.title,
    posterPath: s.posterPath,
    backdropPath: s.backdropPath,
    date: s.date,
    vote: s.vote,
    score: Math.round(x.score * 1000) / 1000,
    reason: x.reason,
  };
}
