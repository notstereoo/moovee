-- Novistar: комнаты — совместный выбор фильма (до 10 человек). Выполнить целиком в Supabase → SQL Editor.
-- Нужны 0001 и 0002 (profiles, media, follows, blocks).
--
-- Клиенты (iOS и веб) не читают и не пишут эти таблицы напрямую: всё идёт через функции ниже,
-- поэтому правила комнаты (кто участник, чей ход, что видно) одни и те же и проверяются на сервере.
--
-- Этапы: lobby (сбор людей) → picking (каждый добавляет фильмы) → voting (свайпы) → finished (итоги).
-- Добавленный фильм сразу считается голосом «за» от того, кто его добавил: свои он не свайпает.

-- ============ Таблицы ============

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[0-9]{6}$'),
  host_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'lobby' check (status in ('lobby', 'picking', 'voting', 'finished')),
  created_at timestamptz not null default now()
);

create table public.room_members (
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  joined_at timestamptz not null default now(),
  ready boolean not null default false,
  -- Вышел после окончания: голоса остаются в итогах.
  left_at timestamptz,
  primary key (room_id, user_id)
);
create index on public.room_members (user_id);

create table public.room_picks (
  room_id uuid not null,
  user_id uuid not null,
  media_type text not null,
  tmdb_id integer not null,
  primary key (room_id, user_id, media_type, tmdb_id),
  foreign key (room_id, user_id) references public.room_members (room_id, user_id) on delete cascade,
  foreign key (media_type, tmdb_id) references public.media (media_type, tmdb_id)
);

create table public.room_votes (
  room_id uuid not null,
  user_id uuid not null,
  media_type text not null,
  tmdb_id integer not null,
  liked boolean not null,
  primary key (room_id, user_id, media_type, tmdb_id),
  foreign key (room_id, user_id) references public.room_members (room_id, user_id) on delete cascade
);

create table public.room_invites (
  room_id uuid not null references public.rooms (id) on delete cascade,
  invitee_id uuid not null references public.profiles (id) on delete cascade,
  inviter_id uuid not null references public.profiles (id) on delete cascade,
  declined boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (room_id, invitee_id)
);
create index on public.room_invites (invitee_id);

-- Неудачные вводы кода: защита от перебора 6 цифр.
create table public.room_join_attempts (
  user_id uuid not null references public.profiles (id) on delete cascade,
  attempted_at timestamptz not null default now()
);
create index on public.room_join_attempts (user_id, attempted_at);

-- RLS включён без политик: прямой доступ клиентам закрыт полностью.
alter table public.rooms enable row level security;
alter table public.room_members enable row level security;
alter table public.room_picks enable row level security;
alter table public.room_votes enable row level security;
alter table public.room_invites enable row level security;
alter table public.room_join_attempts enable row level security;

-- ============ Внутренние функции ============

create or replace function public.room_uid()
returns uuid language plpgsql stable set search_path = '' as $$
declare me uuid := (select auth.uid());
begin
  if me is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  return me;
end $$;

-- Друзья — взаимная подписка без блокировок.
create or replace function public.are_friends(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.follows where follower_id = a and followee_id = b)
     and exists (select 1 from public.follows where follower_id = b and followee_id = a)
     and not exists (select 1 from public.blocks
                     where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a));
$$;

create or replace function public.room_is_member(p_room uuid, p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.room_members m join public.rooms r on r.id = m.room_id
                 where m.room_id = p_room and m.user_id = p_user and m.left_at is null
                   and r.created_at > now() - interval '24 hours');
$$;

-- Сколько фильмов человеку ещё свайпать: все добавленные другими, кроме своих и уже оценённых.
create or replace function public.room_remaining(p_room uuid, p_user uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select count(*) from (
    select distinct p.media_type, p.tmdb_id from public.room_picks p
    where p.room_id = p_room
      and not exists (select 1 from public.room_picks mine where mine.room_id = p_room and mine.user_id = p_user
                        and mine.media_type = p.media_type and mine.tmdb_id = p.tmdb_id)
      and not exists (select 1 from public.room_votes v where v.room_id = p_room and v.user_id = p_user
                        and v.media_type = p.media_type and v.tmdb_id = p.tmdb_id)
  ) left_over;
$$;

-- Переход на следующий этап, когда все участники закончили текущий.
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
                   where m.room_id = p_room and m.left_at is null and public.room_remaining(p_room, m.user_id) > 0) then
      update public.rooms set status = 'finished' where id = p_room;
    end if;
  end if;
end $$;

create or replace function public.room_leave_internal(p_room uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare current_status text; next_host uuid;
begin
  select status into current_status from public.rooms where id = p_room for update;
  if current_status is null then return; end if;
  if current_status = 'finished' then
    update public.room_members set left_at = now() where room_id = p_room and user_id = p_user;
  else
    delete from public.room_members where room_id = p_room and user_id = p_user;
  end if;
  select user_id into next_host from public.room_members
    where room_id = p_room and left_at is null order by joined_at limit 1;
  if next_host is null then
    delete from public.rooms where id = p_room;
    return;
  end if;
  update public.rooms set host_id = next_host where id = p_room and host_id = p_user;
  perform public.room_advance(p_room);
end $$;

-- Добавляет участника. Возвращает пустую строку или код ошибки.
create or replace function public.room_add_member(p_room uuid, p_user uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare current_status text; other uuid;
begin
  select status into current_status from public.rooms
    where id = p_room and created_at > now() - interval '24 hours' for update;
  if current_status is null then return 'not_found'; end if;
  if public.room_is_member(p_room, p_user) then return ''; end if;
  if current_status not in ('lobby', 'picking') then return 'started'; end if;
  if (select count(*) from public.room_members where room_id = p_room and left_at is null) >= 10 then
    return 'full';
  end if;
  -- Человек находится только в одной комнате.
  for other in select room_id from public.room_members where user_id = p_user and left_at is null and room_id <> p_room loop
    perform public.room_leave_internal(other, p_user);
  end loop;
  insert into public.room_members (room_id, user_id) values (p_room, p_user)
    on conflict (room_id, user_id) do update set left_at = null;
  delete from public.room_invites where room_id = p_room and invitee_id = p_user;
  return '';
end $$;

-- ============ Функции для клиентов ============

create or replace function public.create_room()
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); new_id uuid; new_code text; other uuid;
begin
  delete from public.rooms where created_at < now() - interval '24 hours';
  for other in select room_id from public.room_members where user_id = me and left_at is null loop
    perform public.room_leave_internal(other, me);
  end loop;
  loop
    new_code := lpad(floor(random() * 1000000)::int::text, 6, '0');
    begin
      insert into public.rooms (code, host_id) values (new_code, me) returning id into new_id;
      exit;
    exception when unique_violation then
      -- код занят, берём другой
    end;
  end loop;
  insert into public.room_members (room_id, user_id) values (new_id, me);
  return new_id;
end $$;

-- {"room_id": …} или {"error": "not_found" | "full" | "started" | "too_many"}.
create or replace function public.join_room(p_code text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); target uuid; failure text;
begin
  delete from public.room_join_attempts where user_id = me and attempted_at < now() - interval '10 minutes';
  if (select count(*) from public.room_join_attempts where user_id = me) >= 10 then
    return jsonb_build_object('error', 'too_many');
  end if;
  select id into target from public.rooms where code = p_code and created_at > now() - interval '24 hours';
  if target is null then
    insert into public.room_join_attempts (user_id) values (me);
    return jsonb_build_object('error', 'not_found');
  end if;
  failure := public.room_add_member(target, me);
  if failure <> '' then return jsonb_build_object('error', failure); end if;
  return jsonb_build_object('room_id', target);
end $$;

create or replace function public.my_active_room()
returns uuid language sql stable security definer set search_path = '' as $$
  select m.room_id from public.room_members m join public.rooms r on r.id = m.room_id
  where m.user_id = (select auth.uid()) and m.left_at is null and r.created_at > now() - interval '24 hours'
  order by m.joined_at desc limit 1;
$$;

create or replace function public.leave_room(p_room uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid();
begin
  if public.room_is_member(p_room, me) then perform public.room_leave_internal(p_room, me); end if;
end $$;

-- Закрыть комнату для всех может только создатель.
create or replace function public.close_room(p_room uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid();
begin
  delete from public.rooms where id = p_room and host_id = me;
end $$;

-- Кнопка создателя: lobby → picking → voting → finished (последние два — если кто-то завис).
create or replace function public.advance_room(p_room uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); current_status text;
begin
  select status into current_status from public.rooms where id = p_room and host_id = me for update;
  if current_status = 'lobby' then
    if (select count(*) from public.room_members where room_id = p_room and left_at is null) >= 2 then
      update public.rooms set status = 'picking' where id = p_room;
    end if;
  elsif current_status = 'picking' then
    if exists (select 1 from public.room_picks where room_id = p_room) then
      update public.rooms set status = 'voting' where id = p_room;
      perform public.room_advance(p_room);
    end if;
  elsif current_status = 'voting' then
    update public.rooms set status = 'finished' where id = p_room;
  end if;
end $$;

-- Заменяет мой список фильмов (пустой = «пропускаю») и отмечает меня готовым.
-- p_movies: [{media_type, tmdb_id, title, year, poster_path}], не больше 50.
create or replace function public.set_room_picks(p_room uuid, p_movies jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); current_status text;
begin
  select status into current_status from public.rooms where id = p_room for update;
  if current_status is distinct from 'picking' or not public.room_is_member(p_room, me) then return; end if;
  if jsonb_array_length(p_movies) > 50 then
    raise exception 'Room picks limit reached (50)' using errcode = 'check_violation';
  end if;

  insert into public.media (media_type, tmdb_id, title, year, poster_path)
  select distinct on (x.media_type, x.tmdb_id) x.media_type, x.tmdb_id, left(x.title, 300), x.year, x.poster_path
  from jsonb_to_recordset(p_movies) as x (media_type text, tmdb_id int, title text, year text, poster_path text)
  on conflict (media_type, tmdb_id) do nothing;

  delete from public.room_picks where room_id = p_room and user_id = me;
  insert into public.room_picks (room_id, user_id, media_type, tmdb_id)
  select distinct p_room, me, x.media_type, x.tmdb_id
  from jsonb_to_recordset(p_movies) as x (media_type text, tmdb_id int);

  update public.room_members set ready = true where room_id = p_room and user_id = me;
  perform public.room_advance(p_room);
end $$;

create or replace function public.vote_room(p_room uuid, p_type text, p_id integer, p_liked boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); current_status text;
begin
  select status into current_status from public.rooms where id = p_room for update;
  if current_status is distinct from 'voting' or not public.room_is_member(p_room, me) then return; end if;
  if not exists (select 1 from public.room_picks where room_id = p_room and media_type = p_type and tmdb_id = p_id)
     or exists (select 1 from public.room_picks where room_id = p_room and user_id = me
                  and media_type = p_type and tmdb_id = p_id) then
    return;
  end if;
  insert into public.room_votes (room_id, user_id, media_type, tmdb_id, liked)
  values (p_room, me, p_type, p_id, p_liked)
  on conflict (room_id, user_id, media_type, tmdb_id) do update set liked = excluded.liked;
  perform public.room_advance(p_room);
end $$;

-- Всё, что нужно экрану комнаты. null — комнаты нет или я не участник.
-- Чужие голоса и итоги отдаются только тому, кто сам всё пролистал.
create or replace function public.room_state(p_room uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); room public.rooms; my_left bigint; show_results boolean;
begin
  if not public.room_is_member(p_room, me) then return null; end if;
  select * into room from public.rooms where id = p_room;
  my_left := public.room_remaining(p_room, me);
  show_results := room.status = 'finished' or (room.status = 'voting' and my_left = 0);

  return jsonb_build_object(
    'id', room.id,
    'code', room.code,
    'status', room.status,
    'host_id', room.host_id,
    'me', me,
    'members', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', p.id, 'username', p.username, 'display_name', p.display_name, 'avatar_path', p.avatar_path,
        'ready', m.ready, 'left', m.left_at is not null,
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
    -- Порядок у каждого свой, но не меняется между обновлениями.
    'deck', case when room.status <> 'voting' then '[]'::jsonb else (
      select coalesce(jsonb_agg(jsonb_build_object(
        'media_type', d.media_type, 'tmdb_id', d.tmdb_id, 'title', d.title, 'year', d.year, 'poster_path', d.poster_path
      ) order by md5(me::text || d.media_type || d.tmdb_id::text)), '[]'::jsonb)
      from public.media d
      where exists (select 1 from public.room_picks x where x.room_id = p_room
                      and x.media_type = d.media_type and x.tmdb_id = d.tmdb_id)
        and not exists (select 1 from public.room_picks x where x.room_id = p_room and x.user_id = me
                          and x.media_type = d.media_type and x.tmdb_id = d.tmdb_id)
        and not exists (select 1 from public.room_votes v where v.room_id = p_room and v.user_id = me
                          and v.media_type = d.media_type and v.tmdb_id = d.tmdb_id)) end,
    'results', case when not show_results then '[]'::jsonb else (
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
      ) s) end
  );
end $$;

-- Мои друзья для приглашения в эту комнату.
create or replace function public.room_friends(p_room uuid)
returns table (id uuid, username text, display_name text, avatar_path text, in_room boolean, invited boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.username, p.display_name, p.avatar_path,
         public.room_is_member(p_room, p.id),
         exists (select 1 from public.room_invites i where i.room_id = p_room and i.invitee_id = p.id and not i.declined)
  from public.follows f
  join public.profiles p on p.id = f.followee_id
  where f.follower_id = (select auth.uid())
    and public.are_friends((select auth.uid()), p.id)
    and public.room_is_member(p_room, (select auth.uid()))
  order by p.username;
$$;

create or replace function public.invite_to_room(p_room uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid();
begin
  if not public.room_is_member(p_room, me) or not public.are_friends(me, p_user)
     or public.room_is_member(p_room, p_user) then return; end if;
  insert into public.room_invites (room_id, invitee_id, inviter_id) values (p_room, p_user, me)
  on conflict (room_id, invitee_id) do update set inviter_id = excluded.inviter_id, declined = false, created_at = now();
end $$;

-- Приглашения, на которые я ещё не ответил и в комнаты которых ещё можно войти.
create or replace function public.my_room_invites()
returns table (room_id uuid, inviter_id uuid, username text, display_name text, avatar_path text)
language sql stable security definer set search_path = '' as $$
  select i.room_id, p.id, p.username, p.display_name, p.avatar_path
  from public.room_invites i
  join public.rooms r on r.id = i.room_id
  join public.profiles p on p.id = i.inviter_id
  where i.invitee_id = (select auth.uid()) and not i.declined
    and r.status in ('lobby', 'picking') and r.created_at > now() - interval '24 hours'
  order by i.created_at desc;
$$;

create or replace function public.accept_room_invite(p_room uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid(); failure text;
begin
  if not exists (select 1 from public.room_invites where room_id = p_room and invitee_id = me) then
    return jsonb_build_object('error', 'not_found');
  end if;
  failure := public.room_add_member(p_room, me);
  if failure <> '' then return jsonb_build_object('error', failure); end if;
  return jsonb_build_object('room_id', p_room);
end $$;

create or replace function public.decline_room_invite(p_room uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := public.room_uid();
begin
  update public.room_invites set declined = true where room_id = p_room and invitee_id = me;
end $$;

-- ============ Права ============

revoke execute on function
  public.room_uid(), public.are_friends(uuid, uuid), public.room_is_member(uuid, uuid),
  public.room_remaining(uuid, uuid), public.room_advance(uuid), public.room_leave_internal(uuid, uuid),
  public.room_add_member(uuid, uuid)
  from public, anon, authenticated;

revoke execute on function
  public.create_room(), public.join_room(text), public.my_active_room(), public.leave_room(uuid),
  public.close_room(uuid), public.advance_room(uuid), public.set_room_picks(uuid, jsonb),
  public.vote_room(uuid, text, integer, boolean), public.room_state(uuid), public.room_friends(uuid),
  public.invite_to_room(uuid, uuid), public.my_room_invites(), public.accept_room_invite(uuid),
  public.decline_room_invite(uuid)
  from public, anon;

grant execute on function
  public.create_room(), public.join_room(text), public.my_active_room(), public.leave_room(uuid),
  public.close_room(uuid), public.advance_room(uuid), public.set_room_picks(uuid, jsonb),
  public.vote_room(uuid, text, integer, boolean), public.room_state(uuid), public.room_friends(uuid),
  public.invite_to_room(uuid, uuid), public.my_room_invites(), public.accept_room_invite(uuid),
  public.decline_room_invite(uuid)
  to authenticated;
