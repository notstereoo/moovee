# Novistar Web

Веб-клиент того же продукта, что и iOS-приложение. Общий бэкенд — папка `../supabase` (Auth, RLS, TMDB proxy, recommendations).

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

Рекомендации и onboarding требуют миграции `0013_recommendations.sql` и edge-функции `recommend` — см. [`docs/RECOMMENDATIONS.md`](../docs/RECOMMENDATIONS.md).

## Что уже есть

- Вход / регистрация / выход (тот же Supabase Auth + `username` в метаданных); смена аккаунта = logout → login
- Onboarding вкуса (фильмы + актёры) и правка из Settings
- Home: TMDB-ряды + Picks for You / Actors You Love / Collections for You / Trending Collections
- Discover: свайп-колода, фильтры, Watch later; skip → `set_title_feedback` (синхрон с iOS)
- Search: Movies / Series / People / Collections / Users, история в `search_history`
- Страница фильма: трейлер, where to watch, сезоны, галерея, франшиза, similar / recommended
- Оценка и отзыв с лайками и комментариями
- Подборки: Mine / Saved / Discover, лайки и комментарии, редактор тем, Watch later / Watched
- Профиль: редактор, favorites, reviews, follows (Users / Actors / Directors), публичный `/u/[username]`
- Settings: taste, выход, удаление аккаунта
- Дизайн: adaptive collection themes, glass actions, toast с действием Change

## Паритет с iOS

Один продукт и один бэкенд; UI не шарится. Лента постов снята с обеих сторон (`0011_remove_posts`).

### Ручной чеклист

- [ ] Logout → login другим email: другой @username, favorites, search history
- [ ] Deep link `/login?next=/title/550` возвращает на title после входа
- [ ] Первый вход без onboarding → `/onboarding`; Skip/Done сохраняет статус
- [ ] Settings → Favorite movies and actors открывает редактирование вкуса
- [ ] Home показывает Picks / Actors / Collections for You / Trending (если `recommend` задеплоен)
- [ ] Discover left swipe пишет `title_feedback`; после re-login карточка не возвращается
- [ ] Private profile скрывает favorites/collections/reviews у чужих (как iOS)
- [ ] Followers/Following на чужом профиле; Following у себя с сегментами Users/Actors/Directors
- [ ] Toast «Change» после Save to Watch later открывает лист коллекций
