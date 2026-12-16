// Сборка списков: кандидаты из разных источников → оценка → разнообразие.

import { Catalog, TV_GENRES } from "./catalog.ts";
import type { Config } from "./config.ts";
import { addCandidate, type Candidate, diversify, eligible, type Scored, score, toItem } from "./rank.ts";
import { buildProfile, dedupe, excludedKeys, titleSignals } from "./taste.ts";
import type { Details, Item, MediaType, Person, TasteProfile, TitleRef, UserData } from "./types.ts";
import { titleKey } from "./types.ts";

export class CatalogUnavailable extends Error {
  constructor() {
    super("catalog_unavailable");
  }
}

export interface Built {
  profile: TasteProfile;
  movie: Item[];
  tv: Item[];
  actors: Item[];
}

const day = (date: Date) => date.toISOString().slice(0, 10);
const topIds = (table: Record<string, number>, n: number) =>
  Object.entries(table).filter(([, v]) => v > 0).sort((a, b) => b[1] - a[1]).slice(0, n).map(([k]) => Number(k));

/** Разные жанры для тех, о ком ничего не известно: боевик, комедия, драма, триллер, криминал, фантастика. */
const STARTER_GENRES = [28, 35, 18, 53, 80, 878];

async function collect(
  type: MediaType, user: UserData, profile: TasteProfile, details: Map<string, Details>,
  catalog: Catalog, config: Config, today: Date,
): Promise<Map<string, Candidate>> {
  const p = config.params;
  const pool = new Map<string, Candidate>();
  const jobs: Promise<void>[] = [];
  const from = (promise: Promise<import("./types.ts").Summary[]>) =>
    jobs.push(promise.then((items) => items.forEach((s) => addCandidate(pool, s))));

  // Похожие на любимое.
  const seeds = profile.seeds.filter((s) => s.type === type).slice(0, p.maxSeeds);
  const maxWeight = Math.max(1, ...seeds.map((s) => s.weight));
  for (const seed of seeds) {
    const d = details.get(titleKey(seed));
    if (!d) continue;
    const key = titleKey(seed);
    const strength = seed.weight / maxWeight;
    d.recommendations.forEach((s, i) => addCandidate(pool, s, { seed: { key, title: seed.title, strength: strength * (1 - i / 60) } }));
    d.similar.forEach((s) => addCandidate(pool, s, { seed: { key, title: seed.title, strength: strength * 0.45 } }));
  }

  // Фильмографии: сначала названные любимыми, затем те, кто чаще встречается в профиле.
  const actors = dedupe([
    ...user.actors,
    ...topIds(profile.actors, p.maxActors).map((id) => ({ id, name: profile.names[`p${id}`] })),
  ]).slice(0, p.maxActors);
  const directors = dedupe([
    ...user.directors,
    ...topIds(profile.directors, p.maxDirectors).map((id) => ({ id, name: profile.names[`p${id}`] })),
  ]).slice(0, p.maxDirectors);
  for (const a of actors) {
    jobs.push(catalog.filmography(a.id).then((f) => f.acted.filter((s) => s.type === type).forEach((s) => addCandidate(pool, s, { actor: a.id }))));
  }
  for (const d of directors) {
    jobs.push(
      catalog.filmography(d.id).then((f) => f.directed.filter((s) => s.type === type).forEach((s) => addCandidate(pool, s, { director: d.id }))),
    );
  }

  // Жанры и ключевые слова.
  const genreParam = (g: number) => String(type === "tv" ? TV_GENRES[g] ?? g : g);
  const dateKey = type === "tv" ? "first_air_date" : "primary_release_date";
  const floor = String(type === "tv" ? 150 : 400);
  const genres = profile.mode === "popular" ? STARTER_GENRES : topIds(profile.genres, 3);
  for (const g of genres) {
    from(catalog.list(type, `/discover/${type}`, { with_genres: genreParam(g), "vote_count.gte": floor, sort_by: "popularity.desc" }));
  }
  if (profile.mode !== "popular") {
    for (const g of genres.slice(0, 2)) {
      from(catalog.list(type, `/discover/${type}`, { with_genres: genreParam(g), "vote_count.gte": floor, sort_by: "vote_average.desc" }));
    }
    const keywords = topIds(profile.keywords, 6);
    if (keywords.length) {
      from(catalog.list(type, `/discover/${type}`, { with_keywords: keywords.join("|"), "vote_count.gte": "100", sort_by: "popularity.desc" }));
    }
  }

  // Актуальное: тренды недели и свежие релизы.
  from(catalog.list(type, `/trending/${type}/week`));
  from(catalog.list(type, `/discover/${type}`, {
    [`${dateKey}.gte`]: day(new Date(today.getTime() - 180 * 86_400_000)),
    [`${dateKey}.lte`]: day(today),
    "vote_count.gte": "50",
    sort_by: "popularity.desc",
  }));

  await Promise.all(jobs);
  return pool;
}

async function rankPool(
  pool: Map<string, Candidate>, excluded: Set<string>, profile: TasteProfile, catalog: Catalog, config: Config, today: Date,
): Promise<Item[]> {
  const candidates = [...pool.values()].filter((c) => eligible(c.summary, excluded, config, today, profile.muted));
  const first = candidates.map((c) => score(c, profile, config, today)).sort((a, b) => b.score - a.score);
  // Подробности только лучшим: по ним видно актёров, режиссёра и франшизу.
  const top = first.slice(0, config.params.enrich);
  const details = await catalog.detailsMany(top.map((x) => x.candidate.summary));
  const final: Scored[] = first.map((x) => {
    const d = details.get(titleKey(x.candidate.summary));
    if (!d) return x;
    x.candidate.details = d;
    return score(x.candidate, profile, config, today);
  });
  return diversify(final, config.params.listSize).map(toItem);
}

/** Актёры для раздела «фильмы с любимыми актёрами»: названные любимыми и частые в свежих сохранениях. */
export function lovedActors(user: UserData, details: Map<string, Details>): Person[] {
  const counts = new Map<number, { person: Person; count: number }>();
  const recent = [...user.saved].sort((a, b) => b.addedAt.localeCompare(a.addedAt));
  const titles = new Map(recent.map((s) => [titleKey(s), s as TitleRef]));
  for (const key of [...titles.keys()].slice(0, 30)) {
    for (const person of details.get(key)?.cast.slice(0, 5) ?? []) {
      const entry = counts.get(person.id) ?? { person, count: 0 };
      entry.count++;
      counts.set(person.id, entry);
    }
  }
  const frequent = [...counts.values()].filter((e) => e.count >= 2).sort((a, b) => b.count - a.count).map((e) => e.person);
  const chosen = dedupe(user.actors).slice(0, 5);
  const ids = new Set(chosen.map((a) => a.id));
  return [...chosen, ...frequent.filter((a) => !ids.has(a.id)).slice(0, 4)];
}

async function actorItems(
  actors: Person[], excluded: Set<string>, profile: TasteProfile, catalog: Catalog, config: Config, today: Date,
): Promise<Item[]> {
  const lists = await Promise.all(actors.map(async (actor) => {
    const films = await catalog.filmography(actor.id);
    return films.acted
      .filter((s) => eligible(s, excluded, config, today, profile.muted))
      .map((s) => {
        const c: Candidate = { summary: s, seeds: new Map(), actors: new Set([actor.id]), directors: new Set() };
        return { ...score(c, profile, config, today), reason: { type: "actor" as const, name: actor.name } };
      })
      .sort((a, b) => b.score - a.score)
      .slice(0, 20);
  }));
  // По одному фильму от каждого по очереди, чтобы не шли подряд двадцать с одним актёром.
  const result: Item[] = [];
  const seen = new Set<string>();
  for (let i = 0; i < 20; i++) {
    for (const films of lists) {
      const x = films[i];
      if (!x || seen.has(titleKey(x.candidate.summary))) continue;
      seen.add(titleKey(x.candidate.summary));
      result.push(toItem(x));
    }
  }
  return result;
}

export async function buildProfileFor(user: UserData, catalog: Catalog, config: Config) {
  // Сильные сигналы первыми: если названий очень много, подробности получат самые важные.
  const signals = titleSignals(user, config.weights).sort((a, b) => Math.abs(b.weight) - Math.abs(a.weight)).slice(0, 80);
  const recent = [...user.saved].sort((a, b) => b.addedAt.localeCompare(a.addedAt)).slice(0, 30);
  const details = await catalog.detailsMany([...signals, ...recent], 50);
  return { profile: buildProfile(user, details, config), details };
}

export async function build(user: UserData, catalog: Catalog, config: Config, today = new Date()): Promise<Built> {
  const { profile, details } = await buildProfileFor(user, catalog, config);
  const excluded = excludedKeys(user, today, config.params.hiddenCooldownDays);
  const ranked: Record<MediaType, Item[]> = { movie: [], tv: [] };
  for (const type of ["movie", "tv"] as const) {
    const pool = await collect(type, user, profile, details, catalog, config, today);
    ranked[type] = await rankPool(pool, excluded, profile, catalog, config, today);
  }
  const actors = await actorItems(lovedActors(user, details), excluded, profile, catalog, config, today);
  // Пустой результат из-за сбоя каталога не должен затереть прежний список.
  if (!ranked.movie.length && !ranked.tv.length && catalog.failures > 0) throw new CatalogUnavailable();
  return { profile, movie: ranked.movie, tv: ranked.tv, actors };
}
