# Novistar Web

Веб-клиент того же продукта, что и iOS-приложение. Общий бэкенд — папка `../supabase` (Auth, RLS, TMDB proxy).

## Структура монорепо

```
moovee/
  Novistar/     # iOS (SwiftUI)
  web/          # этот клиент (Next.js + React)
  supabase/     # общая БД, мигра, edge-функции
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
- Search, страница фильма/сериала
- Оценка и отзыв, сохранение в подборку
- Свои подборки (включая системные Watch later / Watched)
- Профиль и публичный `/u/[username]`

## Что позже

Лента постов, подписки UI, любимые люди, редактор профиля, карточки подборок как в iOS.
