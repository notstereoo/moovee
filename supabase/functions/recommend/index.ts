// Персональные рекомендации Novistar.
//
//   POST {SUPABASE_URL}/functions/v1/recommend
//   Authorization: Bearer <токен вошедшего пользователя>
//   { "action": "feed" | "refresh" | "actors" | "collections" | "profile", "type": "movie" | "tv", "page": 1 }
//
// Ключ TMDB берётся из того же секрета TMDB_API_KEY, что и у прокси `tmdb`.
// Данные пользователя читаются под его токеном (действует RLS); под service_role пишутся только
// готовые списки, профиль вкуса и общий кэш каталога.

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { type Cache, Catalog, type FetchJSON } from "./catalog.ts";
import { mergeConfig } from "./config.ts";
import { handle, type Kind, type Store, type StoredSet } from "./service.ts";
import type { MediaType, TasteProfile, UserData } from "./types.ts";

declare const EdgeRuntime: { waitUntil(work: Promise<unknown>): void } | undefined;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });

const env = (name: string) => (Deno.env.get(name) ?? "").trim();

/** Новые проекты отдают ключи JSON-объектом, прежние — отдельной переменной. */
function apiKey(legacy: string, modern: string): string {
  const direct = env(legacy);
  if (direct) return direct;
  try {
    return String(Object.values(JSON.parse(env(modern)))[0] ?? "");
  } catch {
    return "";
  }
}

const tmdb: FetchJSON = async (path, params) => {
  const key = env("TMDB_API_KEY");
  if (!key) throw new Error("tmdb_key_not_set");
  const url = new URL(`https://api.themoviedb.org/3${path}`);
  for (const [k, v] of Object.entries(params)) url.searchParams.set(k, v);
  const headers: Record<string, string> = { Accept: "application/json" };
  if (key.startsWith("eyJ")) headers.Authorization = `Bearer ${key}`;
  else url.searchParams.set("api_key", key);
  for (let attempt = 0;; attempt++) {
    const res = await fetch(url, { headers, signal: AbortSignal.timeout(8000) });
    if (res.ok) return await res.json();
    await res.body?.cancel();
    if (res.status !== 429 || attempt >= 2) throw new Error(`tmdb_${res.status}`);
    const wait = Math.min(2, Number(res.headers.get("Retry-After")) || 1);
    await new Promise((resolve) => setTimeout(resolve, wait * 1000));
  }
};

const check = <T>(result: { data: T; error: { message: string } | null }): T => {
  if (result.error) throw new Error(result.error.message);
  return result.data;
};

/** PostgREST отдаёт не больше 1000 строк за раз. */
async function all<T>(query: (from: number, to: number) => PromiseLike<{ data: unknown; error: { message: string } | null }>) {
  const rows: T[] = [];
  for (let from = 0; from < 5000; from += 1000) {
    const chunk = check(await query(from, from + 999)) as T[];
    rows.push(...chunk);
    if (chunk.length < 1000) break;
  }
  return rows;
}

function catalogCache(admin: SupabaseClient): Cache {
  return {
    async getMany(keys) {
      const result = new Map();
      for (let i = 0; i < keys.length; i += 100) {
        const rows = check(await admin.from("catalog_cache").select("key, payload, fetched_at").in("key", keys.slice(i, i + 100)));
        for (const r of rows ?? []) result.set(r.key, { payload: r.payload, fetchedAt: Date.parse(r.fetched_at) });
      }
      return result;
    },
    async put(key, payload) {
      check(await admin.from("catalog_cache").upsert({ key, payload, fetched_at: new Date().toISOString() }));
    },
  };
}

// deno-lint-ignore no-explicit-any
type Row = any;

function store(user: SupabaseClient, admin: SupabaseClient, uid: string): Store {
  // Один запрос за вызов: список читает это дважды (пересчёт и фильтрация), но данные могли измениться только извне.
  let data: Promise<UserData> | null = null;

  const load = async (): Promise<UserData> => {
    const ref = (type: MediaType) => (r: Row) => ({ type, id: r.tmdb_id as number });
    const [movies, series, actors, directors, ratings, items, hidden] = await Promise.all([
      all<Row>((a, b) => user.from("favorite_movies").select("tmdb_id").eq("user_id", uid).order("position").range(a, b)),
      all<Row>((a, b) => user.from("favorite_series").select("tmdb_id").eq("user_id", uid).order("position").range(a, b)),
      all<Row>((a, b) => user.from("favorite_actors").select("person_id, people(name)").eq("user_id", uid).order("position").range(a, b)),
      all<Row>((a, b) => user.from("favorite_directors").select("person_id, people(name)").eq("user_id", uid).order("position").range(a, b)),
      all<Row>((a, b) => user.from("ratings").select("media_type, tmdb_id, rating").eq("user_id", uid).order("tmdb_id").range(a, b)),
      all<Row>((a, b) =>
        user.from("collection_items").select("media_type, tmdb_id, added_at, collections!inner(owner_id, is_watched)")
          .eq("collections.owner_id", uid).order("added_at", { ascending: false }).range(a, b)
      ),
      all<Row>((a, b) => user.from("title_feedback").select("media_type, tmdb_id, updated_at").eq("user_id", uid).eq("active", true).order("tmdb_id").range(a, b)),
    ]);
    const person = (r: Row) => ({ id: r.person_id as number, name: (r.people?.name ?? "") as string });
    return {
      favorites: [...movies.map(ref("movie")), ...series.map(ref("tv"))],
      saved: items.map((r) => ({ type: r.media_type, id: r.tmdb_id, addedAt: r.added_at, watched: r.collections?.is_watched === true })),
      ratings: ratings.map((r) => ({ type: r.media_type, id: r.tmdb_id, rating: r.rating })),
      hidden: hidden.map((r) => ({ type: r.media_type, id: r.tmdb_id, at: r.updated_at })),
      actors: actors.map(person),
      directors: directors.map(person),
    };
  };

  return {
    async revision() {
      const row = check(await admin.from("taste_state").select("revision").eq("user_id", uid).maybeSingle()) as Row;
      return Number(row?.revision ?? 0);
    },
    userData() {
      data ??= load();
      return data;
    },
    async getSet(kind: Kind) {
      const row = check(
        await admin.from("recommendation_sets").select("mode, items, revision, computed_at").eq("user_id", uid).eq("kind", kind).maybeSingle(),
      ) as Row;
      return row ? { mode: row.mode, items: row.items, revision: Number(row.revision), computedAt: Date.parse(row.computed_at) } : null;
    },
    async putSet(kind: Kind, set: StoredSet) {
      check(
        await admin.from("recommendation_sets").upsert({
          user_id: uid, kind, mode: set.mode, items: set.items, revision: set.revision,
          computed_at: new Date(set.computedAt).toISOString(),
        }),
      );
    },
    async putProfile(profile: TasteProfile, revision: number) {
      check(await admin.from("taste_profiles").upsert({ user_id: uid, profile, revision, computed_at: new Date().toISOString() }));
    },
    async publicCollections() {
      const [rows, saved] = await Promise.all([
        // Под токеном пользователя: закрытые профили и блокировки отсекает RLS.
        user.from("collections").select("id, collection_items(media_type, tmdb_id), collection_likes(count)")
          .eq("is_public", true).eq("is_watch_later", false).eq("is_watched", false).neq("owner_id", uid)
          .order("created_at", { ascending: false }).limit(300),
        user.from("saved_collections").select("collection_id").eq("user_id", uid),
      ]);
      const skip = new Set(((check(saved) ?? []) as Row[]).map((r) => r.collection_id));
      return ((check(rows) ?? []) as Row[]).filter((c) => !skip.has(c.id)).map((c) => ({
        id: c.id,
        likes: c.collection_likes?.[0]?.count ?? 0,
        items: (c.collection_items ?? []).map((i: Row) => ({ type: i.media_type, id: i.tmdb_id })),
      }));
    },
    async tryLock() {
      check(await admin.from("taste_state").upsert({ user_id: uid }, { onConflict: "user_id", ignoreDuplicates: true }));
      const rows = check(
        await admin.from("taste_state").update({ computing_since: new Date().toISOString() }).eq("user_id", uid)
          .or(`computing_since.is.null,computing_since.lt.${new Date(Date.now() - 90_000).toISOString()}`).select("user_id"),
      ) as Row[];
      return (rows?.length ?? 0) > 0;
    },
    async unlock() {
      await admin.from("taste_state").update({ computing_since: null }).eq("user_id", uid);
    },
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const url = env("SUPABASE_URL");
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "unauthorized" }, 401);
  const options = { auth: { persistSession: false, autoRefreshToken: false } };
  const user = createClient(url, apiKey("SUPABASE_ANON_KEY", "SUPABASE_PUBLISHABLE_KEYS"), {
    ...options,
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
  // Токен проверяет сервер авторизации: id пользователя из запроса не принимается.
  const { data: auth, error } = await user.auth.getUser(token);
  if (error || !auth.user) return json({ error: "unauthorized" }, 401);

  const admin = createClient(url, apiKey("SUPABASE_SERVICE_ROLE_KEY", "SUPABASE_SECRET_KEYS"), options);
  const body = await req.json().catch(() => ({}));
  const { data: rows } = await admin.from("reco_config").select("key, value");
  const config = mergeConfig(rows ?? []);
  const cache = catalogCache(admin);

  const response = await handle({
    store: store(user, admin, auth.user.id),
    catalog: () => new Catalog(tmdb, cache, { budget: config.params.requestBudget, concurrency: config.params.concurrency }),
    config,
    now: Date.now,
    background: (work) => (typeof EdgeRuntime === "undefined" ? void work : EdgeRuntime.waitUntil(work)),
  }, body ?? {});
  return json(response.body, response.status);
});
