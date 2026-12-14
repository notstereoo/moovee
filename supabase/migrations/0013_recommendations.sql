-- Novistar: персональные рекомендации. Выполнять после 0012_search_history.sql (0011 не обязательна).
-- Файл можно выполнить повторно: всё создаётся «если ещё нет».
--
-- Любимые фильмы, сериалы, актёры и режиссёры, подборки и оценки уже есть в своих таблицах — здесь только то,
-- чего не было: состояние опросника, «не интересно», профиль вкуса, готовые списки и кэш каталога.

-- ============ Опросник при первом входе ============

-- Нет строки — опросник ещё не показывали. Хранится на сервере, чтобы не повторяться на других устройствах.
create table if not exists public.onboarding_state (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  status text not null check (status in ('completed', 'skipped')),
  updated_at timestamptz not null default now()
);

-- Тем, кто уже выбирал любимое, опросник не навязываем: они заполнили профиль сами.
insert into public.onboarding_state (user_id, status)
select user_id, 'completed' from (
  select user_id from public.favorite_movies
  union select user_id from public.favorite_series
  union select user_id from public.favorite_actors
) filled
on conflict (user_id) do nothing;

-- ============ «Не интересно» ============

-- Одна строка на пару (пользователь, название): повтор действия ничего не накапливает.
-- `active = false` — пользователь вернул название в рекомендации (строка остаётся, чтобы старое событие
-- с другого устройства не перекрыло новое).
create table if not exists public.title_feedback (
  user_id uuid not null references public.profiles (id) on delete cascade,
  media_type text not null check (media_type in ('movie', 'tv')),
  tmdb_id integer not null check (tmdb_id > 0),
  active boolean not null default true,
  title text not null default '' check (char_length(title) <= 300),
  poster_path text check (char_length(poster_path) <= 300),
  -- Время действия на устройстве: побеждает более позднее, в каком бы порядке события ни дошли.
  updated_at timestamptz not null default now(),
  primary key (user_id, media_type, tmdb_id)
);

-- ============ Профиль вкуса и готовые списки (пишет только сервер) ============

-- `revision` растёт при любом изменении данных пользователя: по нему видно, что списки устарели.
create table if not exists public.taste_state (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  revision bigint not null default 1,
  computing_since timestamptz
);

create table if not exists public.taste_profiles (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  profile jsonb not null,
  revision bigint not null,
  computed_at timestamptz not null default now()
);

create table if not exists public.recommendation_sets (
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('movie', 'tv', 'actors', 'collections')),
  mode text not null check (mode in ('popular', 'blend', 'personal')),
  items jsonb not null,
  revision bigint not null,
  computed_at timestamptz not null default now(),
  primary key (user_id, kind)
);

-- Кэш ответов TMDB, общий для всех пользователей: один и тот же фильм не запрашивается повторно.
create table if not exists public.catalog_cache (
  key text primary key,
  payload jsonb not null,
  fetched_at timestamptz not null default now()
);

-- Веса алгоритма. Значения по умолчанию — в supabase/functions/recommend/config.ts;
-- строка здесь переопределяет отдельные поля без обновления функции, например:
--   insert into public.reco_config (key, value) values ('weights', '{"favoriteActor": 5}');
create table if not exists public.reco_config (
  key text primary key,
  value jsonb not null
);

-- ============ Отметка «данные изменились» ============

create or replace function public.bump_taste(uid uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  -- При удалении аккаунта строки удаляются каскадом: профиля уже нет, отмечать нечего.
  if uid is null or not exists (select 1 from public.profiles where id = uid) then return; end if;
  insert into public.taste_state (user_id, revision) values (uid, 1)
  on conflict (user_id) do update set revision = public.taste_state.revision + 1;
end;
$$;

-- Для таблиц, где владелец — колонка user_id.
create or replace function public.on_taste_user_row()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform public.bump_taste(case when tg_op = 'DELETE' then old.user_id else new.user_id end);
  return null;
end;
$$;

create or replace function public.on_taste_collection_item()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform public.bump_taste((
    select owner_id from public.collections
    where id = case when tg_op = 'DELETE' then old.collection_id else new.collection_id end));
  return null;
end;
$$;

create or replace function public.on_taste_collection()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform public.bump_taste(old.owner_id);
  return null;
end;
$$;

drop trigger if exists taste_favorite_movies on public.favorite_movies;
create trigger taste_favorite_movies after insert or delete on public.favorite_movies
  for each row execute function public.on_taste_user_row();
drop trigger if exists taste_favorite_series on public.favorite_series;
create trigger taste_favorite_series after insert or delete on public.favorite_series
  for each row execute function public.on_taste_user_row();
drop trigger if exists taste_favorite_actors on public.favorite_actors;
create trigger taste_favorite_actors after insert or delete on public.favorite_actors
  for each row execute function public.on_taste_user_row();
drop trigger if exists taste_favorite_directors on public.favorite_directors;
create trigger taste_favorite_directors after insert or delete on public.favorite_directors
  for each row execute function public.on_taste_user_row();
drop trigger if exists taste_ratings on public.ratings;
create trigger taste_ratings after insert or update or delete on public.ratings
  for each row execute function public.on_taste_user_row();
drop trigger if exists taste_feedback on public.title_feedback;
create trigger taste_feedback after insert or update or delete on public.title_feedback
  for each row execute function public.on_taste_user_row();
drop trigger if exists taste_saved on public.saved_collections;
create trigger taste_saved after insert or delete on public.saved_collections
  for each row execute function public.on_taste_user_row();
drop trigger if exists taste_items on public.collection_items;
create trigger taste_items after insert or delete on public.collection_items
  for each row execute function public.on_taste_collection_item();
drop trigger if exists taste_collections on public.collections;
create trigger taste_collections after delete on public.collections
  for each row execute function public.on_taste_collection();

-- Клиент может только пометить устаревшими свои же списки.
create or replace function public.touch_my_taste()
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.bump_taste((select auth.uid()));
end;
$$;

-- ============ Сохранение опросника ============

-- Одной транзакцией: любимые фильмы, актёры и отметка о прохождении.
-- `p_movies` / `p_actors`: null — шаг пропущен, список не трогаем; массив — список становится именно таким.
-- security invoker: действуют обычные правила доступа и лимит «не больше 10».
create or replace function public.complete_onboarding(
  p_status text, p_movies jsonb default null, p_actors jsonb default null)
returns void language plpgsql security invoker set search_path = '' as $$
declare uid uuid := (select auth.uid()); entry jsonb; idx integer;
begin
  if uid is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_status not in ('completed', 'skipped') then raise exception 'Bad status'; end if;

  if p_movies is not null then
    delete from public.favorite_movies f where f.user_id = uid
      and not exists (select 1 from jsonb_array_elements(p_movies) m where (m ->> 'tmdb_id')::integer = f.tmdb_id);
    for entry, idx in select value, ordinality - 1 from jsonb_array_elements(p_movies) with ordinality loop
      insert into public.media (media_type, tmdb_id, title, year, poster_path)
      values ('movie', (entry ->> 'tmdb_id')::integer, entry ->> 'title', entry ->> 'year', entry ->> 'poster_path')
      on conflict (media_type, tmdb_id) do nothing;
      update public.favorite_movies set position = idx
        where user_id = uid and tmdb_id = (entry ->> 'tmdb_id')::integer;
      if not found then
        insert into public.favorite_movies (user_id, tmdb_id, position)
        values (uid, (entry ->> 'tmdb_id')::integer, idx);
      end if;
    end loop;
  end if;

  if p_actors is not null then
    delete from public.favorite_actors f where f.user_id = uid
      and not exists (select 1 from jsonb_array_elements(p_actors) a where (a ->> 'person_id')::integer = f.person_id);
    for entry, idx in select value, ordinality - 1 from jsonb_array_elements(p_actors) with ordinality loop
      insert into public.people (person_id, name, profile_path)
      values ((entry ->> 'person_id')::integer, entry ->> 'name', entry ->> 'profile_path')
      on conflict (person_id) do nothing;
      update public.favorite_actors set position = idx
        where user_id = uid and person_id = (entry ->> 'person_id')::integer;
      if not found then
        insert into public.favorite_actors (user_id, person_id, position)
        values (uid, (entry ->> 'person_id')::integer, idx);
      end if;
    end loop;
  end if;

  -- Пропуск не отменяет уже пройденный опросник.
  insert into public.onboarding_state (user_id, status) values (uid, p_status)
  on conflict (user_id) do update set
    status = case when public.onboarding_state.status = 'completed' then 'completed' else excluded.status end,
    updated_at = now();
  -- Даже пустой опросник должен дать первую подборку.
  perform public.touch_my_taste();
end;
$$;

-- ============ «Не интересно» ============

-- Повторная отправка того же события (очередь после обрыва сети) ничего не меняет.
create or replace function public.set_title_feedback(
  p_media_type text, p_tmdb_id integer, p_active boolean, p_at timestamptz,
  p_title text default '', p_poster text default null)
returns void language plpgsql security invoker set search_path = '' as $$
declare uid uuid := (select auth.uid());
begin
  if uid is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  insert into public.title_feedback (user_id, media_type, tmdb_id, active, title, poster_path, updated_at)
  values (uid, p_media_type, p_tmdb_id, p_active, coalesce(p_title, ''), p_poster, least(p_at, now()))
  on conflict (user_id, media_type, tmdb_id) do update
    set active = excluded.active, updated_at = excluded.updated_at
    where public.title_feedback.updated_at < excluded.updated_at;
end;
$$;

-- ============ Популярные подборки всей сети ============

-- Лайки плюс сохранения. security definer: строки сохранений видны только владельцу, наружу отдаётся лишь число.
create or replace function public.trending_collections(p_limit integer default 20, p_offset integer default 0)
returns table (id uuid, likes bigint, saves bigint)
language sql stable security definer set search_path = '' as $$
  select ranked.id, ranked.likes, ranked.saves from (
    select c.id, c.created_at,
      (select count(*) from public.collection_likes l where l.collection_id = c.id) as likes,
      (select count(*) from public.saved_collections s where s.collection_id = c.id) as saves
    from public.collections c
    where c.is_public and not c.is_watch_later and not c.is_watched
      and public.can_see_content(c.owner_id)
      and exists (select 1 from public.collection_items i where i.collection_id = c.id)
  ) ranked
  order by ranked.likes + ranked.saves desc, ranked.created_at desc, ranked.id
  limit least(greatest(p_limit, 0), 100) offset greatest(p_offset, 0);
$$;

-- ============ Доступ ============

alter table public.onboarding_state enable row level security;
alter table public.title_feedback enable row level security;
alter table public.taste_state enable row level security;
alter table public.taste_profiles enable row level security;
alter table public.recommendation_sets enable row level security;
alter table public.catalog_cache enable row level security;
alter table public.reco_config enable row level security;

drop policy if exists "onboarding own" on public.onboarding_state;
create policy "onboarding own" on public.onboarding_state for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

drop policy if exists "feedback own" on public.title_feedback;
create policy "feedback own" on public.title_feedback for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Профиль и списки: читать можно только свои, писать — только серверу (service_role обходит RLS).
drop policy if exists "taste state read own" on public.taste_state;
create policy "taste state read own" on public.taste_state for select to authenticated
  using (user_id = (select auth.uid()));
drop policy if exists "taste profile read own" on public.taste_profiles;
create policy "taste profile read own" on public.taste_profiles for select to authenticated
  using (user_id = (select auth.uid()));
drop policy if exists "recommendations read own" on public.recommendation_sets;
create policy "recommendations read own" on public.recommendation_sets for select to authenticated
  using (user_id = (select auth.uid()));
drop policy if exists "reco config read" on public.reco_config;
create policy "reco config read" on public.reco_config for select to authenticated using (true);
-- catalog_cache без политик: клиентам недоступен.

-- Автоматическая выдача прав в проекте выключена: перечисляем явно.
grant select, insert, update on public.onboarding_state to authenticated;
grant select, insert, update on public.title_feedback to authenticated;
grant select on public.taste_state, public.taste_profiles, public.recommendation_sets, public.reco_config
  to authenticated;
grant select, insert, update, delete on
  public.taste_state, public.taste_profiles, public.recommendation_sets, public.catalog_cache, public.reco_config
  to service_role;

revoke execute on function
  public.bump_taste(uuid), public.on_taste_user_row(), public.on_taste_collection_item(), public.on_taste_collection()
  from public, anon, authenticated;
revoke execute on function
  public.complete_onboarding(text, jsonb, jsonb),
  public.set_title_feedback(text, integer, boolean, timestamptz, text, text),
  public.trending_collections(integer, integer),
  public.touch_my_taste()
  from public, anon;
grant execute on function
  public.complete_onboarding(text, jsonb, jsonb),
  public.set_title_feedback(text, integer, boolean, timestamptz, text, text),
  public.trending_collections(integer, integer),
  public.touch_my_taste()
  to authenticated;
