// Тесты рекомендаций. Зависимостей нет:  node --test supabase/functions/tests/reco.test.ts  (Node 22.18+)

import assert from "node:assert/strict";
import { test } from "node:test";

import { type Cache, Catalog, type FetchJSON, parseFilmography } from "../recommend/catalog.ts";
import { rankCollections } from "../recommend/collections.ts";
import { mergeConfig } from "../recommend/config.ts";
import { build, lovedActors } from "../recommend/pipeline.ts";
import { addCandidate, type Candidate, diversify, score } from "../recommend/rank.ts";
import { type Context, handle, type Kind, type Store, type StoredSet } from "../recommend/service.ts";
import { buildProfile, excludedKeys, titleSignals } from "../recommend/taste.ts";
import type { Details, Item, Summary, UserData } from "../recommend/types.ts";
import { titleKey } from "../recommend/types.ts";

const config = mergeConfig();
const TODAY = new Date("2026-12-01T00:00:00Z");

const emptyUser = (extra: Partial<UserData> = {}): UserData => ({
  favorites: [], saved: [], ratings: [], hidden: [], actors: [], directors: [], ...extra,
});

// ---------- Маленький выдуманный каталог в формате TMDB ----------
// Две «вселенные»: фантастика (жанр 878, актёр 10, режиссёр 100) и комедии (жанр 35, актёр 20, режиссёр 200).

const SCIFI = { genre: 878, actor: 10, director: 100 };
const COMEDY = { genre: 35, actor: 20, director: 200 };
const world = (id: number) => (id < 2000 ? SCIFI : COMEDY);
const FILMS = [...Array.from({ length: 30 }, (_, i) => 1000 + i), ...Array.from({ length: 30 }, (_, i) => 2000 + i)];

const listRow = (id: number) => ({
  id, title: `Film ${id}`, poster_path: `/p${id}.jpg`, release_date: "2024-03-01", vote_average: 7,
  vote_count: 900, popularity: 50, genre_ids: [world(id).genre],
});

const rawDetails = (id: number) => {
  const w = world(id);
  const same = FILMS.filter((f) => world(f) === w && f !== id);
  return {
    ...listRow(id),
    genres: [{ id: w.genre }],
    credits: {
      cast: [{ id: w.actor, name: `Actor ${w.actor}` }, { id: id + 5000, name: "Other" }],
      crew: [{ id: id % 4 === 0 ? w.director : w.director + (id % 4), name: "Director", job: "Director" }],
    },
    keywords: { keywords: [{ id: w.genre * 10 }] },
    belongs_to_collection: null,
    recommendations: { results: same.slice(0, 12).map(listRow) },
    similar: { results: same.slice(12, 20).map(listRow) },
  };
};

const fakeTMDB = (log: string[] = []): FetchJSON => async (path, params) => {
  log.push(path);
  const film = path.match(/^\/movie\/(\d+)$/);
  if (film) return rawDetails(Number(film[1]));
  const person = path.match(/^\/person\/(\d+)\/combined_credits$/);
  if (person) {
    const w = Number(person[1]) === COMEDY.actor ? COMEDY : SCIFI;
    return {
      cast: FILMS.filter((f) => world(f) === w).map((f) => ({ ...listRow(f), media_type: "movie", order: 1, character: "Hero" })),
      crew: [],
    };
  }
  if (path.startsWith("/discover/movie") || path === "/trending/movie/week") {
    const wanted = params.with_genres ? Number(params.with_genres) : null;
    return { results: FILMS.filter((f) => !wanted || world(f).genre === wanted).map(listRow) };
  }
  if (path.includes("/tv")) return { results: [] };
  throw new Error(`unexpected ${path}`);
};

function memoryCache(): Cache & { map: Map<string, { payload: unknown; fetchedAt: number }> } {
  const map = new Map<string, { payload: unknown; fetchedAt: number }>();
  return {
    map,
    getMany: async (keys) => new Map(keys.filter((k) => map.has(k)).map((k) => [k, map.get(k)!])),
    put: async (key, payload) => void map.set(key, { payload, fetchedAt: Date.now() }),
  };
}

const catalog = (fetch: FetchJSON = fakeTMDB(), cache: Cache = memoryCache()) =>
  new Catalog(fetch, cache, { budget: 500, concurrency: 4 });

const favorite = (...ids: number[]) => ids.map((id) => ({ type: "movie" as const, id }));
const run = (user: UserData, c = catalog()) => build(user, c, config, TODAY);
const share = (items: Item[], predicate: (i: Item) => boolean, top = 10) =>
  items.slice(0, top).filter(predicate).length / Math.min(top, items.length);

// ---------- Профиль вкуса ----------

test("веса: один вклад на название, повтор и несколько подборок не накручивают", () => {
  const saved = [1, 2, 3].map(() => ({ type: "movie" as const, id: 1000, addedAt: "2026-01-01" }));
  const once = titleSignals(emptyUser({ saved: saved.slice(0, 1) }), config.weights);
  const thrice = titleSignals(emptyUser({ saved }), config.weights);
  assert.deepEqual(thrice, once);
  assert.equal(thrice[0].weight, 2);
});

test("веса: плохая оценка от -2 до -5 сильнее сохранения", () => {
  const rated = (rating: number) =>
    titleSignals(
      emptyUser({ saved: [{ type: "movie", id: 1, addedAt: "" }], ratings: [{ type: "movie", id: 1, rating }] }),
      config.weights,
    )[0].weight;
  assert.deepEqual([1, 2, 3, 4].map(rated), [-5, -4, -3, -2]);
  assert.equal(rated(6), 2);
});

test("веса настраиваются из базы, мусор игнорируется", () => {
  const custom = mergeConfig([
    { key: "weights", value: { favoriteActor: 9, rating: { "1": -1 }, unknown: 1, saved: "a lot" } },
    { key: "params", value: { listSize: 7 } },
  ]);
  assert.equal(custom.weights.favoriteActor, 9);
  assert.equal(custom.weights.rating["1"], -1);
  assert.equal(custom.weights.saved, 2);
  assert.equal(custom.params.listSize, 7);
});

test("нормализация: значения в пределах -1…1 и не растут от количества действий", () => {
  const details = new Map<string, Details>(
    FILMS.map((id) => [`movie:${id}`, { ...(rawDetails(id) as never), type: "movie", id, genres: [world(id).genre], cast: [], directors: [], keywords: [] }]),
  );
  const few = buildProfile(emptyUser({ favorites: favorite(1000, 2000) }), details, config);
  const many = buildProfile(emptyUser({ favorites: favorite(...FILMS.slice(0, 10), ...FILMS.slice(30, 40)) }), details, config);
  assert.equal(few.genres["878"], 1);
  assert.equal(many.genres["878"], 1);
  assert.equal(few.genres["35"], many.genres["35"]);
});

// ---------- Ранжирование ----------

test("любимые фильмы меняют рекомендации", async () => {
  const scifi = await run(emptyUser({ favorites: favorite(1000, 1001, 1002) }));
  const comedy = await run(emptyUser({ favorites: favorite(2000, 2001, 2002) }));
  assert.equal(scifi.profile.mode, "personal");
  assert.ok(share(scifi.movie, (i) => i.id < 2000) >= 0.8, "фантастика наверху");
  assert.ok(share(comedy.movie, (i) => i.id >= 2000) >= 0.8, "комедии наверху");
  assert.ok(["similar", "actor"].includes(scifi.movie[0].reason.type), "причина названа по настоящему совпадению");
});

test("любимый актёр поднимает его фильмы", async () => {
  const built = await run(emptyUser({ actors: [{ id: COMEDY.actor, name: "Actor 20" }] }));
  const cold = await run(emptyUser());
  const comedies = (i: Item) => i.id >= 2000;
  assert.ok(share(built.movie, comedies, 4) > share(cold.movie, comedies, 4), "его фильмы поднялись выше");
  assert.ok(comedies(built.movie[0]));
  assert.equal(built.movie[0].reason.type, "actor");
  assert.ok(built.actors.length > 0 && built.actors.every((i) => i.reason.name === "Actor 20"));
});

test("сохранённое, оценённое и отклонённое не предлагается", async () => {
  const user = emptyUser({
    favorites: favorite(1000),
    saved: [{ type: "movie", id: 1001, addedAt: "2026-01-01" }],
    ratings: [{ type: "movie", id: 1002, rating: 2 }],
    hidden: favorite(1003),
  });
  const built = await run(user);
  const ids = new Set([...built.movie, ...built.actors].map((i) => i.id));
  for (const id of [1000, 1001, 1002, 1003]) assert.ok(!ids.has(id), `${id} исключён`);
  assert.equal(excludedKeys(user).size, 4);
});

test("отклонение опускает похожее", async () => {
  const liked = emptyUser({ favorites: favorite(1000, 2000) });
  const disliked = emptyUser({ favorites: favorite(1000, 2000), ratings: [2001, 2002, 2003].map((id) => ({ type: "movie" as const, id, rating: 1 })) });
  const before = await run(liked);
  const after = await run(disliked);
  assert.ok(share(after.movie, (i) => i.id >= 2000) < share(before.movie, (i) => i.id >= 2000) + 0.01);
  assert.ok(after.profile.genres["35"] < 0);
});

test("пустой профиль: популярное, разные жанры и без выдуманных причин", async () => {
  const built = await run(emptyUser());
  assert.equal(built.profile.mode, "popular");
  assert.equal(built.profile.confidence, 0);
  assert.ok(built.movie.length > 0);
  assert.ok(built.movie.every((i) => i.reason.type === "popular"));
  const top = share(built.movie, (i) => i.id < 2000);
  assert.ok(top >= 0.3 && top <= 0.7, `жанры перемешаны: ${top}`);
});

test("мало данных — смешанный режим, уверенность растёт плавно", async () => {
  const little = await run(emptyUser({ favorites: favorite(1000) }));
  const more = await run(emptyUser({ favorites: favorite(1000, 1001, 1002, 1003) }));
  assert.equal(little.profile.mode, "blend");
  assert.equal(more.profile.mode, "personal");
  assert.ok(more.profile.confidence > little.profile.confidence);
});

test("разнообразие: один режиссёр и франшиза не идут пачкой", () => {
  const pool = new Map<string, Candidate>();
  for (let i = 0; i < 20; i++) {
    const s: Summary = { type: "movie", id: i, title: `${i}`, posterPath: "/p", backdropPath: null, date: "2020-01-01", vote: 7, votes: 500, popularity: 5, genres: [i < 10 ? 28 : 18 + i] };
    addCandidate(pool, s);
    const c = pool.get(titleKey(s))!;
    c.details = { ...s, cast: [], keywords: [], recommendations: [], similar: [], directors: [{ id: i < 10 ? 1 : 100 + i, name: "d" }], franchise: i < 10 ? 7 : null };
  }
  // Десять фильмов одной франшизы оценены выше всех остальных.
  const scored = [...pool.values()].map((c, i) => ({ candidate: c, score: i < 10 ? 5 - i * 0.01 : 4, reason: { type: "genre" as const } }));
  const result = diversify(scored, 20);
  const franchise = result.map((x) => x.candidate.details!.franchise === 7);
  assert.ok(franchise.slice(0, 10).filter(Boolean).length <= 2);
  assert.equal(franchise.filter(Boolean).length, 4);
});

test("оценка: совпавший вкус важнее голой популярности", () => {
  const profile = buildProfile(
    emptyUser({ favorites: favorite(1000, 1001, 1002) }),
    new Map(favorite(1000, 1001, 1002).map((r) => [titleKey(r), { ...r, genres: [878], cast: [], directors: [], keywords: [] } as unknown as Details])),
    config,
  );
  const make = (genre: number, popularity: number): Candidate => ({
    summary: { type: "movie", id: genre, title: "x", posterPath: "/p", backdropPath: null, date: "2024-01-01", vote: 7, votes: 1000, popularity, genres: [genre] },
    seeds: new Map(), actors: new Set(), directors: new Set(),
  });
  assert.ok(score(make(878, 5), profile, config, TODAY).score > score(make(35, 900), profile, config, TODAY).score);
});

test("фильмография: без «в роли себя» и эпизодов", () => {
  const row = (id: number, extra: object) => ({ id, title: `${id}`, media_type: "movie", ...extra });
  const films = parseFilmography({
    cast: [row(1, { order: 0, character: "Neo" }), row(2, { order: 0, character: "Himself" }), row(3, { order: 40 }), { id: 4, name: "Show", media_type: "tv", episode_count: 1 }],
    crew: [row(5, { job: "Director" }), row(6, { job: "Producer" })],
  });
  assert.deepEqual(films.acted.map((s) => s.id), [1]);
  assert.deepEqual(films.directed.map((s) => s.id), [5]);
});

test("актёры раздела: любимые и частые в свежих сохранениях", () => {
  const details = new Map<string, Details>(
    [1, 2, 3].map((id) => [`movie:${id}`, { cast: [{ id: 77, name: "Frequent" }, ...(id === 1 ? [{ id: 88, name: "Once" }] : [])] } as Details]),
  );
  const actors = lovedActors(
    emptyUser({ actors: [{ id: 5, name: "Loved" }], saved: [1, 2, 3].map((id) => ({ type: "movie", id, addedAt: `2026-0${id}-01` })) }),
    details,
  );
  assert.deepEqual(actors.map((a) => a.name), ["Loved", "Frequent"]);
});

test("подборки: близкая по вкусу выше, при пустом профиле — по лайкам", () => {
  const d = (id: number): Details => ({ type: "movie", id, genres: [world(id).genre], cast: [], directors: [], keywords: [], recommendations: [] }) as unknown as Details;
  const details = new Map(FILMS.map((id) => [`movie:${id}`, d(id)]));
  const collections = [
    { id: "comedy", likes: 50, items: favorite(2001, 2002) },
    { id: "scifi", likes: 0, items: favorite(1001, 1002) },
    { id: "empty", likes: 9, items: [] },
  ];
  const personal = buildProfile(emptyUser({ favorites: favorite(1000, 1003) }), details, config);
  assert.deepEqual(rankCollections(collections, personal, details).items.map((x) => x.id), ["scifi", "comedy"]);
  const cold = buildProfile(emptyUser(), details, config);
  assert.deepEqual(rankCollections(collections, cold, details).items.map((x) => x.id), ["comedy", "scifi"]);
});

// ---------- Каталог: кэш и ошибки ----------

test("кэш: повторный пересчёт не ходит в TMDB", async () => {
  const cache = memoryCache();
  const log: string[] = [];
  const user = emptyUser({ favorites: favorite(1000, 1001) });
  await run(user, catalog(fakeTMDB(log), cache));
  const first = log.length;
  await run(user, catalog(fakeTMDB(log), cache));
  assert.ok(first > 0);
  assert.equal(log.length, first);
});

test("ошибки TMDB: часть запросов — не беда, все — исключение, а устаревший кэш выручает", async () => {
  const user = emptyUser({ favorites: favorite(1000, 1001, 1002) });
  const flaky: FetchJSON = async (path, params) => {
    if (path.startsWith("/discover")) throw new Error("tmdb_429");
    return fakeTMDB()(path, params);
  };
  assert.ok((await run(user, catalog(flaky))).movie.length > 0);

  const dead: FetchJSON = async () => {
    throw new Error("tmdb_500");
  };
  await assert.rejects(run(user, catalog(dead)), /catalog_unavailable/);

  const cache = memoryCache();
  await run(user, catalog(fakeTMDB(), cache));
  for (const entry of cache.map.values()) entry.fetchedAt = 0;
  assert.ok((await run(user, catalog(dead, cache))).movie.length > 0);
});

test("бюджет запросов ограничивает обращения к TMDB", async () => {
  const log: string[] = [];
  const limited = new Catalog(fakeTMDB(log), memoryCache(), { budget: 5, concurrency: 2 });
  await limited.detailsMany(favorite(...FILMS));
  assert.equal(log.length, 5);
});

// ---------- API: хранение, синхронизация, изоляция ----------

interface Database {
  users: Map<string, UserData>;
  revisions: Map<string, number>;
  sets: Map<string, StoredSet>;
  locks: Set<string>;
}
const database = (): Database => ({ users: new Map(), revisions: new Map(), sets: new Map(), locks: new Set() });

/** Хранилище «сервера»: то же, что видят все устройства пользователя `uid`, и ничего чужого. */
function memoryStore(db: Database, uid: string): Store {
  return {
    revision: async () => db.revisions.get(uid) ?? 0,
    userData: async () => db.users.get(uid) ?? emptyUser(),
    getSet: async (kind: Kind) => db.sets.get(`${uid}:${kind}`) ?? null,
    putSet: async (kind, set) => void db.sets.set(`${uid}:${kind}`, set),
    putProfile: async () => {},
    publicCollections: async () => [{ id: "c1", likes: 1, items: favorite(1005) }],
    tryLock: async () => (db.locks.has(uid) ? false : (db.locks.add(uid), true)),
    unlock: async () => void db.locks.delete(uid),
  };
}

function context(db: Database, uid: string, options: { fetch?: FetchJSON; now?: number; pending?: Promise<unknown>[] } = {}): Context {
  const cache = memoryCache();
  return {
    store: memoryStore(db, uid),
    catalog: () => catalog(options.fetch ?? fakeTMDB(), cache),
    config,
    now: () => options.now ?? TODAY.getTime(),
    background: (work) => options.pending?.push(work),
  };
}

const change = (db: Database, uid: string, data: UserData) => {
  db.users.set(uid, data);
  db.revisions.set(uid, (db.revisions.get(uid) ?? 0) + 1);
};
type Page = { mode: string; items: Item[]; stale: boolean; total_pages: number };
const feed = async (ctx: Context, action = "feed", page = 1) => (await handle(ctx, { action, type: "movie", page })).body as Page;

test("два устройства получают один и тот же список, разные пользователи — свой", async () => {
  const db = database();
  change(db, "anna", emptyUser({ favorites: favorite(1000, 1001, 1002) }));
  change(db, "boris", emptyUser({ favorites: favorite(2000, 2001, 2002) }));
  const phone = await feed(context(db, "anna"));
  const tablet = await feed(context(db, "anna"));
  const other = await feed(context(db, "boris"));
  assert.deepEqual(tablet.items, phone.items);
  assert.ok(share(phone.items, (i) => i.id < 2000) >= 0.8);
  assert.ok(share(other.items, (i) => i.id >= 2000) >= 0.8);
});

test("сохранённое пропадает сразу, список пересчитывается следом", async () => {
  const db = database();
  const base = emptyUser({ favorites: favorite(1000, 1001, 1002) });
  change(db, "anna", base);
  const first = await feed(context(db, "anna"));
  const picked = first.items[0];
  change(db, "anna", { ...base, hidden: [{ type: "movie", id: picked.id }] });
  const pending: Promise<unknown>[] = [];
  const second = await feed(context(db, "anna", { pending }));
  assert.equal(second.stale, true);
  assert.ok(!second.items.some((i) => i.id === picked.id));
  await Promise.all(pending);
  assert.equal((await feed(context(db, "anna"))).stale, false);
  // Вернули в рекомендации — снова может появиться.
  change(db, "anna", base);
  const restored = await feed(context(db, "anna", { now: TODAY.getTime() + 60_000 }), "refresh");
  assert.ok(restored.items.some((i) => i.id === picked.id));
});

test("refresh пересчитывает сразу: после опросника список уже персональный", async () => {
  const db = database();
  change(db, "anna", emptyUser());
  assert.equal((await feed(context(db, "anna"))).mode, "popular");
  change(db, "anna", emptyUser({ favorites: favorite(1000, 1001, 1002) }));
  assert.equal((await feed(context(db, "anna"), "refresh")).mode, "personal");
});

test("страницы не пересекаются", async () => {
  const db = database();
  change(db, "anna", emptyUser({ favorites: favorite(1000) }));
  const one = await feed(context(db, "anna"));
  const two = await feed(context(db, "anna"), "feed", 2);
  assert.ok(one.total_pages >= 2);
  assert.equal(new Set([...one.items, ...two.items].map((i) => i.id)).size, one.items.length + two.items.length);
});

test("сбой каталога: есть прежний список — отдаём его, нет — 503", async () => {
  const dead: FetchJSON = async () => {
    throw new Error("down");
  };
  const db = database();
  change(db, "anna", emptyUser({ favorites: favorite(1000) }));
  assert.equal((await handle(context(db, "anna", { fetch: dead }), { action: "feed" })).status, 503);
  const good = await feed(context(db, "anna"));
  change(db, "anna", emptyUser({ favorites: favorite(1001) }));
  const after = await handle(context(db, "anna", { fetch: dead, now: TODAY.getTime() + 60_000 }), { action: "refresh" });
  assert.equal(after.status, 200);
  assert.equal((after.body as Page).stale, true);
  assert.ok(good.items.length > 0);
});

test("ошибка базы — 500 без подробностей наружу", async () => {
  const ctx = context(database(), "anna");
  ctx.store.getSet = async () => {
    throw new Error("secret table name");
  };
  const original = console.error;
  console.error = () => {};
  const response = await handle(ctx, { action: "feed" });
  console.error = original;
  assert.deepEqual(response, { status: 500, body: { error: "internal" } });
  assert.equal((await handle(context(database(), "a"), { action: "drop" })).status, 400);
});

test("подборки через API", async () => {
  const db = database();
  change(db, "anna", emptyUser({ favorites: favorite(1000, 1001) }));
  const response = await handle(context(db, "anna"), { action: "collections" });
  assert.deepEqual((response.body as { items: { id: string }[] }).items.map((x) => x.id), ["c1"]);
});

// ---------- Мультфильмы и срок «не интересно» ----------

const details = (id: number, genres: number[]) => [`movie:${id}`, {
  type: "movie" as const, id, title: `T${id}`, posterPath: "/p.jpg", backdropPath: null, date: "2024-01-01", vote: 7,
  votes: 900, popularity: 10, genres, cast: [], directors: [], keywords: [], franchise: null, recommendations: [], similar: [],
}] as const;

test("мультфильмы не предлагаются без явного интереса", () => {
  const user: UserData = { favorites: [], saved: [], ratings: [], hidden: favorite(1, 2, 3), actors: [], directors: [] };
  const films = new Map([details(1, [16, 35]), details(2, [16, 35]), details(3, [16, 35]), details(4, [16])]);
  const muted = buildProfile(user, films, config).muted;
  assert.ok(muted.includes(16));
  assert.ok(!muted.includes(35));
  assert.ok(!buildProfile({ ...user, hidden: [], favorites: favorite(4) }, films, config).muted.includes(16));
});

test("«не интересно» действует две недели, потом название может вернуться", () => {
  const at = (days: number) => new Date(TODAY.getTime() - days * 86_400_000).toISOString();
  const user: UserData = {
    favorites: [], saved: [], ratings: [], actors: [], directors: [],
    hidden: [{ type: "movie", id: 1, at: at(10) }, { type: "movie", id: 2, at: at(20) }],
  };
  const keys = excludedKeys(user, TODAY, config.params.hiddenCooldownDays);
  assert.ok(keys.has("movie:1"));
  assert.ok(!keys.has("movie:2"));
});
