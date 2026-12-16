// Действия API поверх хранилища: кэш готовых списков, пересчёт и постраничная выдача.

import { Catalog } from "./catalog.ts";
import { type PublicCollection, rankCollections } from "./collections.ts";
import type { Config } from "./config.ts";
import { build, buildProfileFor, CatalogUnavailable } from "./pipeline.ts";
import { excludedKeys } from "./taste.ts";
import type { Item, Mode, TasteProfile, UserData } from "./types.ts";
import { titleKey } from "./types.ts";

export type Kind = "movie" | "tv" | "actors" | "collections";

export interface StoredSet {
  mode: Mode;
  items: unknown[];
  revision: number;
  computedAt: number;
}

/** Данные одного вошедшего пользователя: реализация обязана не выходить за его пределы. */
export interface Store {
  revision(): Promise<number>;
  userData(): Promise<UserData>;
  getSet(kind: Kind): Promise<StoredSet | null>;
  putSet(kind: Kind, set: StoredSet): Promise<void>;
  putProfile(profile: TasteProfile, revision: number): Promise<void>;
  /** Открытые подборки других людей, кроме уже сохранённых. */
  publicCollections(): Promise<PublicCollection[]>;
  /** Не дать двум устройствам пересчитывать одновременно. */
  tryLock(): Promise<boolean>;
  unlock(): Promise<void>;
}

export interface Context {
  store: Store;
  catalog: () => Catalog;
  config: Config;
  now: () => number;
  /** Доделать после ответа (в Edge Runtime — waitUntil). */
  background: (work: Promise<unknown>) => void;
}

export interface Request_ {
  action?: string;
  type?: string;
  page?: number;
  page_size?: number;
}

export interface Response_ {
  status: number;
  body: unknown;
}

async function recompute(ctx: Context): Promise<void> {
  const revision = await ctx.store.revision();
  const built = await build(await ctx.store.userData(), ctx.catalog(), ctx.config, new Date(ctx.now()));
  const stored = (items: Item[]): StoredSet => ({ mode: built.profile.mode, items, revision, computedAt: ctx.now() });
  await ctx.store.putProfile(built.profile, revision);
  await ctx.store.putSet("movie", stored(built.movie));
  await ctx.store.putSet("tv", stored(built.tv));
  await ctx.store.putSet("actors", stored(built.actors));
}

async function recomputeCollections(ctx: Context): Promise<void> {
  const revision = await ctx.store.revision();
  const user = await ctx.store.userData();
  const catalog = ctx.catalog();
  const { profile, details } = await buildProfileFor(user, catalog, ctx.config);
  const collections = await ctx.store.publicCollections();
  const more = await catalog.detailsMany(collections.flatMap((c) => c.items.slice(0, 12)).slice(0, 600), 40);
  const ranked = rankCollections(collections, profile, new Map([...more, ...details]));
  await ctx.store.putSet("collections", { mode: ranked.mode, items: ranked.items, revision, computedAt: ctx.now() });
}

/** Пересчёт под замком; если другое устройство уже считает — не мешаем. */
async function locked(ctx: Context, work: () => Promise<void>, mustHave: boolean): Promise<void> {
  const got = await ctx.store.tryLock();
  if (!got && !mustHave) return;
  try {
    await work();
  } finally {
    if (got) await ctx.store.unlock();
  }
}

async function current(ctx: Context, kind: Kind, force: boolean, mayRefresh: boolean): Promise<{ set: StoredSet; stale: boolean }> {
  const p = ctx.config.params;
  const work = () => (kind === "collections" ? recomputeCollections(ctx) : recompute(ctx));
  let set = await ctx.store.getSet(kind);
  let revision = await ctx.store.revision();
  const maxAge = (kind === "collections" ? p.collectionsMaxAgeHours : p.maxAgeHours) * 3_600_000;
  const isStale = (s: StoredSet) => s.revision !== revision || ctx.now() - s.computedAt > maxAge;
  const tooSoon = set !== null && set.revision === revision && ctx.now() - set.computedAt < p.refreshCooldownSeconds * 1000;

  if (!set || (force && !tooSoon)) {
    try {
      await locked(ctx, work, !set);
    } catch (error) {
      if (!set) throw error;
      return { set, stale: true };
    }
    set = (await ctx.store.getSet(kind)) ?? set;
    if (!set) throw new CatalogUnavailable();
    // Первый замок создаёт строку состояния: ревизию читаем заново.
    revision = await ctx.store.revision();
    return { set, stale: isStale(set) };
  }
  const stale = isStale(set);
  // Прежний список отдаём сразу, новый считаем следом.
  if (stale && mayRefresh) ctx.background(locked(ctx, work, false).catch(() => {}));
  return { set, stale };
}

export async function handle(ctx: Context, request: Request_): Promise<Response_> {
  const action = request.action ?? "feed";
  const type = request.type === "tv" ? "tv" : "movie";
  const page = Math.max(1, Math.floor(Number(request.page) || 1));
  // Подборки — это только id: их можно отдать все сразу.
  const limit = action === "collections" ? 300 : 50;
  const size = Math.min(limit, Math.max(1, Math.floor(Number(request.page_size) || 20)));

  const paginate = <T>(items: T[], set: StoredSet, stale: boolean): Response_ => ({
    status: 200,
    body: {
      mode: set.mode,
      items: items.slice((page - 1) * size, page * size),
      page,
      total_pages: Math.max(1, Math.ceil(items.length / size)),
      stale,
      computed_at: new Date(set.computedAt).toISOString(),
    },
  });

  try {
    switch (action) {
      case "feed":
      case "refresh":
      case "actors": {
        const kind: Kind = action === "actors" ? "actors" : type;
        // Следующие страницы берём из того же списка, чтобы порядок не менялся под пальцем.
        const { set, stale } = await current(ctx, kind, action === "refresh", page === 1);
        // Исключения применяются при чтении: только что сохранённое пропадает сразу.
        const excluded = excludedKeys(await ctx.store.userData(), new Date(ctx.now()), ctx.config.params.hiddenCooldownDays);
        const items = (set.items as Item[]).filter((i) => i.type === type && !excluded.has(titleKey(i)));
        return paginate(items, set, stale);
      }
      case "collections": {
        const { set, stale } = await current(ctx, "collections", false, page === 1);
        return paginate(set.items, set, stale);
      }
      case "profile": {
        const revision = await ctx.store.revision();
        const { profile } = await buildProfileFor(await ctx.store.userData(), ctx.catalog(), ctx.config);
        await ctx.store.putProfile(profile, revision);
        return { status: 200, body: { profile, revision } };
      }
      default:
        return { status: 400, body: { error: "unknown_action" } };
    }
  } catch (error) {
    if (error instanceof CatalogUnavailable) return { status: 503, body: { error: "catalog_unavailable" } };
    console.error("recommend failed:", error);
    return { status: 500, body: { error: "internal" } };
  }
}
