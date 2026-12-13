# Novistar Web

Веб-клиент того же продукта, что и iOS-приложение. Общий бэкенд — папка `../supabase` (Auth, RLS, TMDB proxy).

## Структура монорепо

```
moovee/
  Novistar/     # iOS (SwiftUI)
  web/          # этот клиент (Next.js + React)
  supabase/     # общая БД, RLS, edge-функции
```

Правило: схема данных меняется в `supabase/migrations`; UI каждого клиента — отдельно.

## Запуск

1. Скопируйте env:

```bash
cp .env.local.example .env.local
```

2. Вставьте те же значения, что в `Config/Secrets.xcconfig` у iOS:
   - `NEXT_PUBLIC_SUPABASE_URL`
   - `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`
   - `NEXT_PUBLIC_TMDB_PROXY_URL` (= `…/functions/v1/tmdb`)

3. Установите зависимости и стартуйте:

```bash
npm install
npm run dev
```

Откройте [http://localhost:3000](http://localhost:3000).

## Что уже есть

- Вход / регистрация (тот же Supabase Auth + `username` в метаданных)
- Home: ряды каталога через TMDB proxy
- Discover: свайп-колода, фильтры, Watch later / skip, локальная память вкуса
- Search: Movies / Series / People / Collections / Users, история в `search_history`
- Страница фильма: трейлер, where to watch, сезоны, галерея, франшиза, similar / recommended, возраст, tagline
- Оценка и отзыв с лайками и комментариями
- Подборки: Mine / Saved / Discover, лайки и комментарии, редактор тем, Watch later / Watched
- Профиль: редактор, аватар (crop + Storage), баннер из пресета или кадра фильма, favorites с reorder, follows, `/u/[username]`
- Settings: выход, удаление аккаунта
- Дизайн: adaptive collection themes, glass actions, toast

## Паритет с iOS

Один продукт и один бэкенд; UI не шарится. Лента постов снята с обеих сторон.
