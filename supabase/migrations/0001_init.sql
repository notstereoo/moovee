-- CineBoard: ядро схемы. Выполнить целиком в Supabase → SQL Editor, затем 0002_social.sql.
--
-- Идентификаторы пользовательских сущностей (uuid) совпадают с локальными id в SwiftData.
-- Фильмы и сериалы: media_type ('movie' | 'tv') + tmdb_id. В приложении сериал имеет отрицательный id (−tmdb_id),
-- клиент переводит: id < 0 → ('tv', -id), иначе ('movie', id).

-- ============ Справочники (кэш TMDB, общий для всех) ============

create table public.media (
  media_type text not null check (media_type in ('movie', 'tv')),
  tmdb_id integer not null check (tmdb_id > 0),
  title text not null,
  year text,
  poster_path text,
  backdrop_path text,
  runtime integer,
  genres text not null default '',
  updated_at timestamptz not null default now(),
  primary key (media_type, tmdb_id)
);

create table public.people (
  person_id integer primary key check (person_id > 0),
  name text not null,
  profile_path text,
  known_for_department text
);

-- ============ Профили ============

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,20}$'),
  display_name text not null default '' check (char_length(display_name) <= 40),
  bio text not null default '' check (char_length(bio) <= 160),
  is_private boolean not null default false,
  saved_themes text not null default '',
  favorites_theme_id text not null default '',
  banner_media_type text check (banner_media_type in ('movie', 'tv')),
  banner_tmdb_id integer,
  banner_backdrop text not null default '',
  banner_poster text not null default '',
  banner_title text not null default '',
  avatar_path text,
  created_at timestamptz not null default now()
);

-- ============ Оценки и отзывы (раздельно) ============

-- Оценка: можно поставить без текста. Одна на пару (пользователь, фильм/сериал).
create table public.ratings (
  user_id uuid not null references public.profiles (id) on delete cascade,
  media_type text not null,
  tmdb_id integer not null,
  rating integer not null check (rating between 1 and 10),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, media_type, tmdb_id),
  foreign key (media_type, tmdb_id) references public.media (media_type, tmdb_id)
);
create index on public.ratings (media_type, tmdb_id);

-- Отзыв: только текст. Один на пару (автор, фильм/сериал). Оценка берётся из ratings.
create table public.reviews (
  id uuid primary key,
  author_id uuid not null references public.profiles (id) on delete cascade,
  media_type text not null,
  tmdb_id integer not null,
  body text not null check (char_length(body) between 1 and 1000),
  has_spoilers boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (author_id, media_type, tmdb_id),
  foreign key (media_type, tmdb_id) references public.media (media_type, tmdb_id)
);
create index on public.reviews (media_type, tmdb_id);
create index on public.reviews (author_id, created_at desc);

-- ============ Подборки ============

create table public.collections (
  id uuid primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  title text not null,
  details text not null default '',
  is_public boolean not null default false,
  cover_poster_path text,
  theme_id text not null default '',
  pin_position integer not null default -1,
  is_watch_later boolean not null default false,
  is_watched boolean not null default false,
  created_at timestamptz not null default now()
);
create index on public.collections (owner_id);

create table public.collection_items (
  id uuid primary key,
  collection_id uuid not null references public.collections (id) on delete cascade,
  media_type text not null,
  tmdb_id integer not null,
  added_at timestamptz not null default now(),
  position integer not null default 0,
  foreign key (media_type, tmdb_id) references public.media (media_type, tmdb_id)
);
create index on public.collection_items (collection_id);

-- Чужая подборка, сохранённая себе.
create table public.saved_collections (
  user_id uuid not null references public.profiles (id) on delete cascade,
  collection_id uuid not null references public.collections (id) on delete cascade,
  saved_at timestamptz not null default now(),
  primary key (user_id, collection_id)
);

-- ============ Любимое: четыре отдельные таблицы (порядок + лимит 10) ============

create table public.favorite_movies (
  user_id uuid not null references public.profiles (id) on delete cascade,
  media_type text not null default 'movie' check (media_type = 'movie'),
  tmdb_id integer not null,
  position integer not null check (position >= 0),
  added_at timestamptz not null default now(),
  primary key (user_id, tmdb_id),
  foreign key (media_type, tmdb_id) references public.media (media_type, tmdb_id)
);

create table public.favorite_series (
  user_id uuid not null references public.profiles (id) on delete cascade,
  media_type text not null default 'tv' check (media_type = 'tv'),
  tmdb_id integer not null,
  position integer not null check (position >= 0),
  added_at timestamptz not null default now(),
  primary key (user_id, tmdb_id),
  foreign key (media_type, tmdb_id) references public.media (media_type, tmdb_id)
);

create table public.favorite_actors (
  user_id uuid not null references public.profiles (id) on delete cascade,
  person_id integer not null references public.people (person_id),
  position integer not null check (position >= 0),
  added_at timestamptz not null default now(),
  primary key (user_id, person_id)
);

create table public.favorite_directors (
  user_id uuid not null references public.profiles (id) on delete cascade,
  person_id integer not null references public.people (person_id),
  position integer not null check (position >= 0),
  added_at timestamptz not null default now(),
  primary key (user_id, person_id)
);

-- Подписка на человека (основа для уведомлений «вышел новый фильм»).
create table public.person_follows (
  user_id uuid not null references public.profiles (id) on delete cascade,
  person_id integer not null references public.people (person_id),
  created_at timestamptz not null default now(),
  primary key (user_id, person_id)
);

-- ============ Подписки между людьми ============

create table public.follows (
  follower_id uuid not null references public.profiles (id) on delete cascade,
  followee_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, followee_id),
  check (follower_id <> followee_id)
);
create index on public.follows (followee_id);

-- ============ Функции ============

-- Содержимое профиля видно: себе или если профиль не закрытый.
create or replace function public.can_see_content(owner uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select owner = (select auth.uid())
      or not coalesce((select is_private from public.profiles where id = owner), true);
$$;

-- Подборку можно видеть: владельцу, либо если она публичная и профиль открыт.
create or replace function public.can_see_collection(cid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.collections c
    where c.id = cid
      and (c.owner_id = (select auth.uid())
           or (c.is_public and public.can_see_content(c.owner_id)))
  );
$$;

-- Занят ли никнейм (нужно до входа, на экране регистрации).
create or replace function public.username_available(name text)
returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from public.profiles where username = lower(name));
$$;

-- Счётчики сохранений: сами строки видны только владельцу, число — всем.
create or replace function public.save_count(cid uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select count(*) from public.saved_collections where collection_id = cid;
$$;

create or replace function public.total_saves(owner uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select count(*) from public.saved_collections s
  join public.collections c on c.id = s.collection_id
  where c.owner_id = owner and c.is_public;
$$;

-- Средняя оценка сообщества: учитываются все оценки (в том числе из закрытых профилей), без авторов.
create or replace function public.community_rating(p_type text, p_id integer)
returns table (average double precision, votes bigint)
language sql stable security definer set search_path = '' as $$
  select avg(rating)::double precision, count(*)
  from public.ratings where media_type = p_type and tmdb_id = p_id;
$$;

-- updated_at обновляется автоматически.
create or replace function public.set_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger ratings_updated before update on public.ratings
  for each row execute function public.set_updated_at();
create trigger reviews_updated before update on public.reviews
  for each row execute function public.set_updated_at();

-- Лимит «любимого»: не больше N строк на пользователя (N — аргумент триггера).
create or replace function public.enforce_favorites_limit()
returns trigger language plpgsql set search_path = '' as $$
declare n integer;
begin
  execute format('select count(*) from public.%I where user_id = $1', tg_table_name) into n using new.user_id;
  if n >= tg_argv[0]::integer then
    raise exception 'Favorites limit reached (%)', tg_argv[0] using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

create trigger limit_favorite_movies before insert on public.favorite_movies
  for each row execute function public.enforce_favorites_limit(10);
create trigger limit_favorite_series before insert on public.favorite_series
  for each row execute function public.enforce_favorites_limit(10);
create trigger limit_favorite_actors before insert on public.favorite_actors
  for each row execute function public.enforce_favorites_limit(10);
create trigger limit_favorite_directors before insert on public.favorite_directors
  for each row execute function public.enforce_favorites_limit(10);

-- Профиль создаётся автоматически при регистрации; никнейм берётся из метаданных.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, username)
  values (new.id, lower(new.raw_user_meta_data ->> 'username'));
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ============ RLS ============

alter table public.media enable row level security;
alter table public.people enable row level security;
alter table public.profiles enable row level security;
alter table public.ratings enable row level security;
alter table public.reviews enable row level security;
alter table public.collections enable row level security;
alter table public.collection_items enable row level security;
alter table public.saved_collections enable row level security;
alter table public.favorite_movies enable row level security;
alter table public.favorite_series enable row level security;
alter table public.favorite_actors enable row level security;
alter table public.favorite_directors enable row level security;
alter table public.person_follows enable row level security;
alter table public.follows enable row level security;

-- Справочники: читать и добавлять новые строки может любой вошедший; менять уже созданные — нельзя
-- (иначе один пользователь испортил бы название фильма всем). Обновление снимков — позже, с сервера.
create policy "media read" on public.media for select to authenticated using (true);
create policy "media insert" on public.media for insert to authenticated with check (true);
create policy "people read" on public.people for select to authenticated using (true);
create policy "people insert" on public.people for insert to authenticated with check (true);

-- profiles: видны всем вошедшим (имя, аватар, счётчики); менять можно только свой.
create policy "profiles read" on public.profiles for select to authenticated using (true);
create policy "profiles update own" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy "profiles delete own" on public.profiles for delete to authenticated
  using (id = (select auth.uid()));

-- ratings / reviews: читать — если содержимое профиля автора видно; писать — только своё.
create policy "ratings read" on public.ratings for select to authenticated
  using (public.can_see_content(user_id));
create policy "ratings write own" on public.ratings for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "reviews read" on public.reviews for select to authenticated
  using (public.can_see_content(author_id));
create policy "reviews write own" on public.reviews for all to authenticated
  using (author_id = (select auth.uid())) with check (author_id = (select auth.uid()));

-- collections и их содержимое
create policy "collections read" on public.collections for select to authenticated
  using (owner_id = (select auth.uid()) or (is_public and public.can_see_content(owner_id)));
create policy "collections write own" on public.collections for all to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));

create policy "items read" on public.collection_items for select to authenticated
  using (public.can_see_collection(collection_id));
create policy "items write own" on public.collection_items for all to authenticated
  using (exists (select 1 from public.collections c where c.id = collection_id and c.owner_id = (select auth.uid())))
  with check (exists (select 1 from public.collections c where c.id = collection_id and c.owner_id = (select auth.uid())));

create policy "saved own" on public.saved_collections for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- любимое: видно, если содержимое профиля видно; менять — только своё
create policy "fav movies read" on public.favorite_movies for select to authenticated
  using (public.can_see_content(user_id));
create policy "fav movies write own" on public.favorite_movies for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "fav series read" on public.favorite_series for select to authenticated
  using (public.can_see_content(user_id));
create policy "fav series write own" on public.favorite_series for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "fav actors read" on public.favorite_actors for select to authenticated
  using (public.can_see_content(user_id));
create policy "fav actors write own" on public.favorite_actors for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "fav directors read" on public.favorite_directors for select to authenticated
  using (public.can_see_content(user_id));
create policy "fav directors write own" on public.favorite_directors for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "person follows own" on public.person_follows for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- follows: список виден вошедшим (счётчики, списки); менять можно только свои подписки
create policy "follows read" on public.follows for select to authenticated using (true);
create policy "follows insert own" on public.follows for insert to authenticated
  with check (follower_id = (select auth.uid()));
create policy "follows delete own" on public.follows for delete to authenticated
  using (follower_id = (select auth.uid()));

-- ============ Права API (автоматическая выдача при создании проекта выключена) ============

grant usage on schema public to anon, authenticated;

grant select, insert on public.media, public.people to authenticated;
grant select, insert, update, delete on
  public.profiles, public.ratings, public.reviews, public.collections, public.collection_items,
  public.saved_collections, public.favorite_movies, public.favorite_series, public.favorite_actors,
  public.favorite_directors, public.person_follows, public.follows
  to authenticated;

grant execute on function public.username_available(text) to anon, authenticated;
grant execute on function public.save_count(uuid), public.total_saves(uuid),
  public.community_rating(text, integer) to authenticated;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
-- Прямого insert в profiles нет: профиль создаёт только триггер.

-- ============ Хранилище аватаров ============

insert into storage.buckets (id, name, public) values ('avatars', 'avatars', true)
  on conflict (id) do nothing;

create policy "avatars read" on storage.objects for select using (bucket_id = 'avatars');
create policy "avatars write own" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatars update own" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatars delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
