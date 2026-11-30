// Прокси к TMDB: ключ хранится только здесь, в секрете TMDB_API_KEY.
// Чтобы заменить ключ, достаточно поменять секрет в Supabase (Edge Functions → Secrets); приложение трогать не нужно.
//
// Запрос приложения:  GET {SUPABASE_URL}/functions/v1/tmdb/movie/603?language=en-US
// Уходит в TMDB:      GET https://api.themoviedb.org/3/movie/603?language=en-US  (+ ключ)

const TMDB = "https://api.themoviedb.org/3";

// Только то, что нужно приложению: чужие запросы к вашему ключу так не пройдут.
const ALLOWED = /^\/(movie|tv|person|collection|search\/(movie|tv|person)|discover\/(movie|tv)|trending\/(movie|tv)\/(day|week)|genre\/(movie|tv)\/list|configuration)(\/[A-Za-z0-9_\/-]+)?$/;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method !== "GET") return json({ error: "method_not_allowed" }, 405);

  const url = new URL(req.url);
  // Путь приходит как /tmdb/<путь TMDB> (иногда с префиксом /functions/v1).
  const path = url.pathname.replace(/^(\/functions\/v1)?\/tmdb/, "");
  if (!ALLOWED.test(path) || path.includes("..")) return json({ error: "path_not_allowed" }, 403);

  const key = (Deno.env.get("TMDB_API_KEY") ?? "").trim();
  if (!key) return json({ error: "tmdb_key_not_set" }, 500);

  // Ключ-токен v4 (начинается с eyJ) идёт в заголовке, обычный ключ v3 — в параметре запроса.
  const upstream = new URL(TMDB + path);
  url.searchParams.forEach((v, k) => {
    if (k !== "api_key") upstream.searchParams.set(k, v);
  });
  const headers: Record<string, string> = { Accept: "application/json" };
  if (key.startsWith("eyJ")) headers["Authorization"] = `Bearer ${key}`;
  else upstream.searchParams.set("api_key", key);

  const res = await fetch(upstream, { headers });
  // Ошибки TMDB (401, 429, 404) отдаём как есть: приложение их уже умеет разбирать.
  return new Response(res.body, {
    status: res.status,
    headers: {
      ...CORS,
      "Content-Type": res.headers.get("Content-Type") ?? "application/json",
      // Каталог меняется редко: кэш на час снижает нагрузку и расход лимита ключа.
      "Cache-Control": res.ok ? "public, max-age=3600" : "no-store",
    },
  });
});

function json(body: unknown, status: number) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}
