-- Любимых актёров и режиссёров можно добавлять без лимита (лимит 10 остаётся только у фильмов и сериалов).
drop trigger if exists limit_favorite_actors on public.favorite_actors;
drop trigger if exists limit_favorite_directors on public.favorite_directors;
