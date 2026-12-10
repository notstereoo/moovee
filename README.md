# Novistar

Соцсеть о кино («Pinterest для фильмов»). Один продукт, один бэкенд, два клиента.

```
Novistar/   iOS (SwiftUI)
web/        Web (Next.js + React)
supabase/   Auth, Postgres + RLS, TMDB proxy
```

Аккаунты и данные общие: регистрация в вебе = тот же логин в iOS.

## Клиенты

| | Где | Запуск |
|---|---|---|
| iOS | `Novistar/` | XcodeGen → Xcode; секреты в `Config/Secrets.xcconfig` (см. example) |
| Web | `web/` | `cd web && cp .env.local.example .env.local && npm i && npm run dev` |

Секреты одинаковые по смыслу: `SUPABASE_URL`, publishable key, `TMDB_PROXY_URL`.

## Как вести две версии

1. **Контракт данных** — только `supabase/migrations` (+ edge functions).
2. **Фича только UI** — правите один клиент.
3. **Фича с данными** — миграция → затем iOS и/или web (лучше одним PR, если оба затронуты).
4. UI-код между Swift и React **не шарится**.

Подробнее про веб: [`web/README.md`](web/README.md). План продукта: [`PLAN.md`](PLAN.md).

Как коммитить вдвоём (ветки, PR, конфликты): [`CONTRIBUTING.md`](CONTRIBUTING.md).
