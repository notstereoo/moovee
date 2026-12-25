-- Novistar: что с этим фильмом или сериалом делали люди, на которых я подписан.
-- Выполнить целиком в Supabase → SQL Editor. Нужны 0001 и 0002. Повторный запуск безопасен.
--
-- Списки «Saved» и «Watched» закрыты от других, поэтому функция выполняется с правами владельца (security definer)
-- и отдаёт из них только отметку по одному тайтлу. Закрытые профили и блокировки отсекает can_see_content.
-- Из обычных подборок видны названия только открытых.

create or replace function public.title_social_proof(p_type text, p_id integer)
returns table (
  user_id uuid, username text, display_name text, avatar_path text,
  rating integer, review text, has_spoilers boolean,
  favorite boolean, watched boolean, saved boolean, lists text[], last_at timestamptz)
language sql stable security definer set search_path = '' as $$
  with people as (
    select p.id, p.username, p.display_name, p.avatar_path
    from public.follows f
    join public.profiles p on p.id = f.followee_id
    where f.follower_id = (select auth.uid()) and public.can_see_content(p.id)
  ),
  -- Где у этих людей лежит тайтл: системные списки и открытые подборки.
  items as (
    select c.owner_id, c.title, c.is_watched, c.is_watch_later, c.is_public, i.added_at
    from public.collection_items i
    join public.collections c on c.id = i.collection_id
    where i.media_type = p_type and i.tmdb_id = p_id
      and c.owner_id in (select id from people)
      and (c.is_watched or c.is_watch_later or c.is_public)
  ),
  lists as (
    select owner_id,
      bool_or(is_watched) as watched,
      bool_or(is_watch_later) as saved,
      coalesce(array_agg(distinct title) filter (where is_public and not is_watched and not is_watch_later), '{}') as titles,
      max(added_at) as at
    from items group by owner_id
  ),
  favorites as (
    select user_id, added_at from public.favorite_movies where p_type = 'movie' and tmdb_id = p_id
    union all
    select user_id, added_at from public.favorite_series where p_type = 'tv' and tmdb_id = p_id
  )
  select
    p.id, p.username, p.display_name, p.avatar_path,
    r.rating, v.body, coalesce(v.has_spoilers, false),
    f.user_id is not null,
    coalesce(l.watched, false),
    coalesce(l.saved, false) or cardinality(coalesce(l.titles, '{}')) > 0,
    coalesce(l.titles, '{}'),
    greatest(r.updated_at, v.updated_at, f.added_at, l.at)
  from people p
  left join public.ratings r on r.user_id = p.id and r.media_type = p_type and r.tmdb_id = p_id
  left join public.reviews v on v.author_id = p.id and v.media_type = p_type and v.tmdb_id = p_id
  left join favorites f on f.user_id = p.id
  left join lists l on l.owner_id = p.id
  where r.user_id is not null or v.id is not null or f.user_id is not null or l.owner_id is not null
  order by greatest(r.updated_at, v.updated_at, f.added_at, l.at) desc
  limit 100;
$$;

revoke execute on function public.title_social_proof(text, integer) from public, anon;
grant execute on function public.title_social_proof(text, integer) to authenticated;
