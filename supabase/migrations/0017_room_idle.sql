-- Novistar: комната, в которой 10 минут никто ничего не делает, закрывается сама.
-- Выполнить целиком в Supabase → SQL Editor после 0015. Повторный запуск безопасен.
--
-- Действие — это вход и выход, «Ready», добавление фильмов, свайпы, «Finish», приглашения и настройки.
-- Просто открытый экран комнаты действием не считается: приложение опрашивает сервер само.

alter table public.rooms add column if not exists active_at timestamptz not null default now();

create or replace function public.stamp_room() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.active_at := now();
  return new;
end $$;

drop trigger if exists stamp_room on public.rooms;
create trigger stamp_room before update on public.rooms
  for each row execute function public.stamp_room();

create or replace function public.touch_room() returns trigger
language plpgsql security definer set search_path = '' as $$
declare target uuid;
begin
  if tg_op = 'DELETE' then target := old.room_id; else target := new.room_id; end if;
  update public.rooms set active_at = now() where id = target and active_at < now();
  return null;
end $$;

drop trigger if exists touch_room on public.room_members;
create trigger touch_room after insert or update or delete on public.room_members
  for each row execute function public.touch_room();
drop trigger if exists touch_room on public.room_picks;
create trigger touch_room after insert or delete on public.room_picks
  for each row execute function public.touch_room();
drop trigger if exists touch_room on public.room_votes;
create trigger touch_room after insert or update or delete on public.room_votes
  for each row execute function public.touch_room();
drop trigger if exists touch_room on public.room_invites;
create trigger touch_room after insert or update on public.room_invites
  for each row execute function public.touch_room();

create or replace function public.close_idle_rooms() returns void
language sql security definer set search_path = '' as $$
  delete from public.rooms where active_at < now() - interval '10 minutes';
$$;

revoke execute on function public.stamp_room(), public.touch_room(), public.close_idle_rooms()
  from public, anon, authenticated;

-- Проверка раз в минуту, даже если приложение ни у кого не открыто.
create extension if not exists pg_cron;
select cron.schedule('close-idle-rooms', '* * * * *', 'select public.close_idle_rooms()');
