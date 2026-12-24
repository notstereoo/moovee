-- Novistar: комнаты — общий «Tinder», настройки и новые раунды. Выполнить целиком в Supabase → SQL Editor после 0014.
--
-- Создатель в настройках комнаты (до «Start») выбирает режим:
--   discover    — общая лента по фильтрам создателя, одна и та же у всех;
--   collections — как раньше: каждый добавляет фильмы, потом свайпает чужие.
-- После итогов создатель может начать новый раунд: комната и люди остаются.
-- Ленту из каталога по очереди достраивают сами клиенты, но порядок и состав хранит сервер:
-- страницу принимают только один раз, поэтому у всех первый и сотый фильм совпадают.
-- После «Start» новые люди в комнату не входят.

alter table public.rooms
  add column mode text check (mode in ('collections', 'discover')),
  add column filter jsonb,
  -- Какую страницу каталога ждём следующей.
  add column next_page integer,
  -- Настройки создателя: фильтры как он их выбрал, сколько карточек на раунд, могут ли гости приглашать.
  add column settings_filter jsonb,
  add column card_limit integer check (card_limit between 5 and 200),
  add column guests_invite boolean not null default true;

alter table public.rooms drop constraint rooms_status_check;
alter table public.rooms add constraint rooms_status_check
  check (status in ('lobby', 'picking', 'voting', 'swiping', 'finished'));

-- Комнаты, где уже выбирают фильмы, продолжают в старом режиме.
update public.rooms set mode = 'collections' where status <> 'lobby';

-- Нажал «Finish»: больше не свайпает и видит итоги.
alter table public.room_members add column done boolean not null default false;

create table public.room_deck (
  room_id uuid not null references public.rooms (id) on delete cascade,
  position integer not null,
  media_type text not null,
  tmdb_id integer not null,
  primary key (room_id, media_type, tmdb_id),
  unique (room_id, position),
  foreign key (media_type, tmdb_id) references public.media (media_type, tmdb_id)
);
alter table public.room_deck enable row level security;

-- ============ Внутренние функции ============

create or replace function public.room_advance(p_room uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare current_status text;
begin
  select status into current_status from public.rooms where id = p_room for update;
  if current_status = 'picking' then
    if not exists (select 1 from public.room_members where room_id = p_room and left_at is null and not ready)
       and exists (select 1 from public.room_picks where room_id = p_room) then
      update public.rooms set status = 'voting' where id = p_room;
      current_status := 'voting';
    end if;
  end if;
  if current_status = 'voting' then
    if not exists (select 1 from public.room_members m
                   where m.room_id = p_room and m.left_at is null and not m.done
                     and public.room_remaining(p_room, m.user_id) > 0) then
      update public.rooms set status = 'finished' where id = p_room;
    end if;
  elsif current_status = 'swiping' then
    if not exists (select 1 from public.room_members
                   where room_id = p_room and left_at is null and not done) then
      update public.rooms set status = 'finished' where id = p_room;
    end if;
  end if;
end $$;

-- Как в 0014, но войти можно только до «Start».
create or replace function public.room_add_member(p_room uuid, p_user uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare current_status text; other uuid;
begin
  select status into current_status from public.rooms
    where id = p_room and created_at > now() - interval '24 hours' for update;
  if current_status is null then return 'not_found'; end if;
  if public.room_is_member(p_room, p_user) then return ''; end if;
  if current_status <> 'lobby' then return 'started'; end if;
  if (select count(*) from public.room_members where room_id = p_room and left_at is null) >= 10 then
    return 'full';
  end if;
  for other in select room_id from public.room_members where user_id = p_user and left_at is null and room_id <> p_room loop
    perform public.room_leave_internal(other, p_user);
  end loop;
  insert into public.room_members (room_id, user_id) values (p_room, p_user)
    on conflict (room_id, user_id) do update set left_at = null;
  delete from public.room_invites where room_id = p_room and invitee_id = p_user;
  return '';
end $$;

create or replace function public.my_room_invites()
returns table (room_id uuid, inviter_id uuid, username text, display_name text, avatar_path text)
language sql stable security definer set search_path = '' as $$
  select i.room_id, p.id, p.username, p.display_name, p.avatar_path
  from public.room_invites i
  join public.rooms r on r.id = i.room_id
  join public.profiles p on p.id = i.inviter_id
  where i.invitee_id = (select auth.uid()) and not i.declined
    and r.status = 'lobby' and r.created_at > now() - interval '24 hours'
  order by i.created_at desc;
$$;

-- Дописывает фильмы в конец общей ленты, повторы пропускает.
create or replace function public.room_append_deck(p_room uuid, p_movies jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare last_position integer;
begin
  if jsonb_array_length(p_movies) > 40 then
    raise exception 'Too many movies in one page' using errcode = 'check_violation';
  end if;

  insert into public.media (media_type, tmdb_id, title, year, poster_path)
  select distinct on (x.media_type, x.tmdb_id) x.media_type, x.tmdb_id, left(x.title, 300), x.year, x.poster_path
  from jsonb_to_recordset(p_movies) as x (media_type text, tmdb_id int, title text, year text, poster_path text)
  on conflict (media_type, tmdb_id) do nothing;

  select coalesce(max(position), 0) into last_position from public.room_deck where room_id = p_room;
  if last_position >= 2000 then return; end if;

  insert into public.room_deck (room_id, position, media_type, tmdb_id)
  select p_room, last_position + row_number() over (order by y.first_seen), y.media_type, y.tmdb_id
  from (
    select x.media_type, x.tmdb_id, min(x.n) as first_seen
    from (
      select e.value ->> 'media_type' as media_type, (e.value ->> 'tmdb_id')::int as tmdb_id, e.n
      from jsonb_array_elements(p_movies) with ordinality as e (value, n)
    ) x
    where not exists (select 1 from public.room_deck d
                      where d.room_id = p_room and d.media_type = x.media_type and d.tmdb_id = x.tmdb_id)
    group by x.media_type, x.tmdb_id
  ) y;
end $$;

-- ============ Функции для клиентов ============

-- Как в 0014, плюс новый этап: на нём создатель может подвести итоги за всех.
create or replace function public.advance_room(p_room uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); current_status text;
begin
  select status into current_status from public.rooms where id = p_room and host_id = me for update;
  if current_status = 'lobby' then
    -- «Start» в режиме подборок. Общая лента стартует через start_room_swipe.
    if (select count(*) from public.room_members where room_id = p_room and left_at is null) >= 2 then
      update public.rooms set status = 'picking', mode = 'collections' where id = p_room;
    end if;
  elsif current_status = 'picking' then
    if exists (select 1 from public.room_picks where room_id = p_room) then
      update public.rooms set status = 'voting' where id = p_room;
      perform public.room_advance(p_room);
    end if;
  elsif current_status in ('voting', 'swiping') then
    update public.rooms set status = 'finished' where id = p_room;
  end if;
end $$;

-- Настройки комнаты. Только создатель и только до «Start».
create or replace function public.set_room_settings(
  p_room uuid, p_mode text, p_filter jsonb, p_card_limit integer, p_guests_invite boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid();
begin
  update public.rooms
  set mode = p_mode, settings_filter = p_filter, card_limit = p_card_limit, guests_invite = p_guests_invite
  where id = p_room and host_id = me and status = 'lobby';
end $$;

-- «Start» в режиме общей ленты: фильтры и первая страница.
create or replace function public.start_room_swipe(p_room uuid, p_filter jsonb, p_page integer, p_movies jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); room public.rooms;
begin
  select * into room from public.rooms where id = p_room for update;
  if room.host_id is distinct from me or room.status <> 'lobby' then return; end if;
  if (select count(*) from public.room_members where room_id = p_room and left_at is null) < 2
     or jsonb_array_length(p_movies) = 0 then return; end if;
  perform public.room_append_deck(p_room, p_movies);
  update public.rooms set mode = 'discover', filter = p_filter, next_page = p_page + 1, status = 'swiping'
  where id = p_room;
end $$;

-- Новый раунд: тот же код и те же люди, всё выбранное и пролистанное стирается, настройки остаются.
create or replace function public.restart_room(p_room uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid();
begin
  perform 1 from public.rooms where id = p_room and host_id = me and status = 'finished' for update;
  if not found then return; end if;
  delete from public.room_votes where room_id = p_room;
  delete from public.room_picks where room_id = p_room;
  delete from public.room_deck where room_id = p_room;
  delete from public.room_invites where room_id = p_room;
  delete from public.room_members where room_id = p_room and left_at is not null;
  update public.room_members set ready = false, done = false where room_id = p_room;
  -- Комната живёт сутки с начала последнего раунда.
  update public.rooms set status = 'lobby', filter = null, next_page = null, created_at = now() where id = p_room;
end $$;

-- Как в 0014, но гостям приглашать можно, только если создатель разрешил.
create or replace function public.invite_to_room(p_room uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid();
begin
  if not public.room_is_member(p_room, me) or not public.are_friends(me, p_user)
     or public.room_is_member(p_room, p_user) then return; end if;
  if not exists (select 1 from public.rooms where id = p_room and (guests_invite or host_id = me)) then return; end if;
  insert into public.room_invites (room_id, invitee_id, inviter_id) values (p_room, p_user, me)
  on conflict (room_id, invitee_id) do update set inviter_id = excluded.inviter_id, declined = false, created_at = now();
end $$;

-- Следующая страница ленты. Принимается только та, которую ждём: второй такой же запрос ничего не делает.
create or replace function public.extend_room_deck(p_room uuid, p_page integer, p_movies jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); room public.rooms;
begin
  select * into room from public.rooms where id = p_room for update;
  if room.status is distinct from 'swiping' or room.next_page is distinct from p_page
     or not public.room_is_member(p_room, me) then return; end if;
  perform public.room_append_deck(p_room, p_movies);
  update public.rooms set next_page = p_page + 1 where id = p_room;
end $$;

create or replace function public.vote_room(p_room uuid, p_type text, p_id integer, p_liked boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); current_status text;
begin
  select status into current_status from public.rooms where id = p_room for update;
  if current_status is null or current_status not in ('voting', 'swiping') or not public.room_is_member(p_room, me)
     or exists (select 1 from public.room_members where room_id = p_room and user_id = me and done) then
    return;
  end if;
  if current_status = 'voting' then
    if not exists (select 1 from public.room_picks where room_id = p_room and media_type = p_type and tmdb_id = p_id)
       or exists (select 1 from public.room_picks where room_id = p_room and user_id = me
                    and media_type = p_type and tmdb_id = p_id) then
      return;
    end if;
  elsif not exists (select 1 from public.room_deck k join public.rooms r on r.id = k.room_id
                    where k.room_id = p_room and k.media_type = p_type and k.tmdb_id = p_id
                      and (r.card_limit is null or k.position <= r.card_limit)) then
    return;
  end if;
  insert into public.room_votes (room_id, user_id, media_type, tmdb_id, liked)
  values (p_room, me, p_type, p_id, p_liked)
  on conflict (room_id, user_id, media_type, tmdb_id) do update set liked = excluded.liked;
  -- Пролистал все карточки раунда — закончил.
  if current_status = 'swiping' then
    update public.room_members set done = true
    where room_id = p_room and user_id = me
      and (select count(*) from public.room_votes v where v.room_id = p_room and v.user_id = me)
          >= (select card_limit from public.rooms where id = p_room);
  end if;
  perform public.room_advance(p_room);
end $$;

-- «Отменить»: вернуть карточку, пока итоги не подведены и я не закончил.
create or replace function public.unvote_room(p_room uuid, p_type text, p_id integer)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); current_status text;
begin
  select status into current_status from public.rooms where id = p_room for update;
  if current_status is null or current_status not in ('voting', 'swiping') or not public.room_is_member(p_room, me)
     or exists (select 1 from public.room_members where room_id = p_room and user_id = me and done) then
    return;
  end if;
  delete from public.room_votes
  where room_id = p_room and user_id = me and media_type = p_type and tmdb_id = p_id;
end $$;

-- «Я всё»: каждый заканчивает, когда хочет; когда закончили все — итоги.
create or replace function public.finish_swiping(p_room uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); current_status text;
begin
  select status into current_status from public.rooms where id = p_room for update;
  if current_status is null or current_status not in ('voting', 'swiping')
     or not public.room_is_member(p_room, me) then return; end if;
  update public.room_members set done = true where room_id = p_room and user_id = me;
  perform public.room_advance(p_room);
end $$;

-- Всё, что нужно экрану комнаты. null — комнаты нет или я не участник.
-- Чужие голоса и итоги отдаются только тому, кто сам закончил.
create or replace function public.room_state(p_room uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := public.room_uid(); room public.rooms; my_left bigint; me_done boolean; show_results boolean;
begin
  if not public.room_is_member(p_room, me) then return null; end if;
  select * into room from public.rooms where id = p_room;
  select done into me_done from public.room_members where room_id = p_room and user_id = me;
  my_left := public.room_remaining(p_room, me);
  show_results := room.status = 'finished'
    or (room.status = 'voting' and (me_done or my_left = 0))
    or (room.status = 'swiping' and me_done);

  return jsonb_build_object(
    'id', room.id,
    'code', room.code,
    'status', room.status,
    'mode', room.mode,
    'filter', room.filter,
    'settings_filter', room.settings_filter,
    'card_limit', room.card_limit,
    'guests_invite', room.guests_invite,
    'next_page', room.next_page,
    'deck_size', (select count(*) from public.room_deck where room_id = p_room),
    'host_id', room.host_id,
    'me', me,
    'members', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id, 'username', p.username, 'display_name', p.display_name, 'avatar_path', p.avatar_path,
        'ready', m.ready, 'left', m.left_at is not null, 'done', m.done,
        'swiped', (select count(*) from public.room_votes v where v.room_id = p_room and v.user_id = m.user_id),
        'remaining', public.room_remaining(p_room, m.user_id)
      ) order by m.joined_at), '[]'::jsonb)
      from public.room_members m join public.profiles p on p.id = m.user_id where m.room_id = p_room),
    'my_picks', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'media_type', d.media_type, 'tmdb_id', d.tmdb_id, 'title', d.title, 'year', d.year, 'poster_path', d.poster_path
      ) order by d.title), '[]'::jsonb)
      from public.room_picks x join public.media d using (media_type, tmdb_id)
      where x.room_id = p_room and x.user_id = me),
    'pool_count', (select count(distinct (media_type, tmdb_id)) from public.room_picks where room_id = p_room),
    'deck_total', (
      select count(distinct (x.media_type, x.tmdb_id)) from public.room_picks x
      where x.room_id = p_room
        and not exists (select 1 from public.room_picks mine where mine.room_id = p_room and mine.user_id = me
                          and mine.media_type = x.media_type and mine.tmdb_id = x.tmdb_id)),
    'deck', case
      -- Общая лента: по порядку, ближайшие 40 из тех, что я ещё не свайпал.
      when room.status = 'swiping' and not me_done then (
        select coalesce(jsonb_agg(jsonb_build_object(
          'media_type', s.media_type, 'tmdb_id', s.tmdb_id, 'title', s.title, 'year', s.year,
          'poster_path', s.poster_path
        ) order by s.position), '[]'::jsonb)
        from (
          select k.position, d.media_type, d.tmdb_id, d.title, d.year, d.poster_path
          from public.room_deck k join public.media d using (media_type, tmdb_id)
          where k.room_id = p_room
            and (room.card_limit is null or k.position <= room.card_limit)
            and not exists (select 1 from public.room_votes v where v.room_id = p_room and v.user_id = me
                              and v.media_type = k.media_type and v.tmdb_id = k.tmdb_id)
          order by k.position limit 40
        ) s)
      -- Подборки: порядок у каждого свой, но не меняется между обновлениями.
      when room.status = 'voting' and not me_done then (
        select coalesce(jsonb_agg(jsonb_build_object(
          'media_type', d.media_type, 'tmdb_id', d.tmdb_id, 'title', d.title, 'year', d.year, 'poster_path', d.poster_path
        ) order by md5(me::text || d.media_type || d.tmdb_id::text)), '[]'::jsonb)
        from public.media d
        where exists (select 1 from public.room_picks x where x.room_id = p_room
                        and x.media_type = d.media_type and x.tmdb_id = d.tmdb_id)
          and not exists (select 1 from public.room_picks x where x.room_id = p_room and x.user_id = me
                            and x.media_type = d.media_type and x.tmdb_id = d.tmdb_id)
          and not exists (select 1 from public.room_votes v where v.room_id = p_room and v.user_id = me
                            and v.media_type = d.media_type and v.tmdb_id = d.tmdb_id))
      else '[]'::jsonb end,
    'results', case
      when not show_results then '[]'::jsonb
      -- Общая лента: всё, до чего дошёл хоть кто-то, — столько, сколько пролистал самый быстрый.
      when room.mode = 'discover' then (
        select coalesce(jsonb_agg(jsonb_build_object(
          'media_type', s.media_type, 'tmdb_id', s.tmdb_id, 'title', s.title, 'year', s.year,
          'poster_path', s.poster_path, 'supporters', to_jsonb(s.supporters)
        ) order by cardinality(s.supporters) desc, s.position), '[]'::jsonb)
        from (
          select k.position, d.media_type, d.tmdb_id, d.title, d.year, d.poster_path,
            array(select v.user_id from public.room_votes v
                  where v.room_id = p_room and v.liked and v.media_type = k.media_type and v.tmdb_id = k.tmdb_id)
              as supporters
          from public.room_deck k join public.media d using (media_type, tmdb_id)
          where k.room_id = p_room
            and exists (select 1 from public.room_votes v where v.room_id = p_room
                          and v.media_type = k.media_type and v.tmdb_id = k.tmdb_id)
        ) s)
      else (
        select coalesce(jsonb_agg(jsonb_build_object(
          'media_type', s.media_type, 'tmdb_id', s.tmdb_id, 'title', s.title, 'year', s.year,
          'poster_path', s.poster_path, 'supporters', to_jsonb(s.supporters)
        ) order by cardinality(s.supporters) desc, s.title), '[]'::jsonb)
        from (
          select d.media_type, d.tmdb_id, d.title, d.year, d.poster_path,
            array(
              select x.user_id from public.room_picks x
                where x.room_id = p_room and x.media_type = d.media_type and x.tmdb_id = d.tmdb_id
              union
              select v.user_id from public.room_votes v
                where v.room_id = p_room and v.liked and v.media_type = d.media_type and v.tmdb_id = d.tmdb_id
            ) as supporters
          from public.media d
          where exists (select 1 from public.room_picks x where x.room_id = p_room
                          and x.media_type = d.media_type and x.tmdb_id = d.tmdb_id)
        ) s)
      end
  );
end $$;

-- ============ Права ============

revoke execute on function public.room_append_deck(uuid, jsonb) from public, anon, authenticated;

revoke execute on function
  public.set_room_settings(uuid, text, jsonb, integer, boolean), public.restart_room(uuid),
  public.start_room_swipe(uuid, jsonb, integer, jsonb),
  public.extend_room_deck(uuid, integer, jsonb), public.unvote_room(uuid, text, integer), public.finish_swiping(uuid)
  from public, anon;

grant execute on function
  public.set_room_settings(uuid, text, jsonb, integer, boolean), public.restart_room(uuid),
  public.start_room_swipe(uuid, jsonb, integer, jsonb),
  public.extend_room_deck(uuid, integer, jsonb), public.unvote_room(uuid, text, integer), public.finish_swiping(uuid)
  to authenticated;
