-- Novistar: соавторы коллекций, уведомления и копии сохранённых коллекций.
-- Выполнить целиком в Supabase → SQL Editor. Нужны 0001, 0002 и 0014. Повторный запуск безопасен.

-- ============ Таблицы ============

create table if not exists public.collection_collaborators (
  collection_id uuid not null references public.collections (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  -- Закрепление в профиле у каждого своё.
  pin_position integer not null default -1,
  added_at timestamptz not null default now(),
  primary key (collection_id, user_id)
);
create index if not exists collection_collaborators_user on public.collection_collaborators (user_id);

-- Только приглашения без ответа: после ответа или отмены строка удаляется.
create table if not exists public.collection_invites (
  collection_id uuid not null references public.collections (id) on delete cascade,
  invitee_id uuid not null references public.profiles (id) on delete cascade,
  inviter_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (collection_id, invitee_id)
);
create index if not exists collection_invites_invitee on public.collection_invites (invitee_id);

-- Кто добавил фильм.
alter table public.collection_items
  add column if not exists added_by uuid references public.profiles (id) on delete set null;

-- Один фильм — один раз в подборке (повторы оставляем самые ранние).
delete from public.collection_items a using public.collection_items b
where a.collection_id = b.collection_id and a.media_type = b.media_type and a.tmdb_id = b.tmdb_id
  and (a.added_at, a.id) > (b.added_at, b.id);
create unique index if not exists collection_items_unique_title
  on public.collection_items (collection_id, media_type, tmdb_id);

alter table public.notifications add column if not exists room_id uuid references public.rooms (id) on delete set null;
-- Ответ на приглашение: 'accepted' или 'declined'.
alter table public.notifications add column if not exists resolution text;
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check check (type in (
  'follow', 'review_like', 'review_comment', 'repost', 'collection_like',
  'collab_invite', 'collab_accepted', 'collab_removed', 'room_invite'));

-- Сохранённые: либо следуют за оригиналом (auto_sync), либо хранят копию на момент сохранения.
alter table public.saved_collections add column if not exists auto_sync boolean not null default false;
alter table public.saved_collections add column if not exists snapshot jsonb;
alter table public.saved_collections add column if not exists author_id uuid;
alter table public.saved_collections add column if not exists author_deleted boolean not null default false;
-- Копия должна пережить удаление оригинала, поэтому без каскада.
alter table public.saved_collections drop constraint if exists saved_collections_collection_id_fkey;

-- ============ Права доступа ============

create or replace function public.is_collaborator(cid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.collection_collaborators
                 where collection_id = cid and user_id = (select auth.uid()));
$$;

create or replace function public.can_edit_collection(cid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.collections where id = cid and owner_id = (select auth.uid()))
      or public.is_collaborator(cid);
$$;

create or replace function public.can_see_collection(cid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.collections c
    where c.id = cid
      and (c.owner_id = (select auth.uid())
           or public.is_collaborator(c.id)
           or (c.is_public and public.can_see_content(c.owner_id)))
  );
$$;

drop policy if exists "collections read" on public.collections;
create policy "collections read" on public.collections for select to authenticated
  using (owner_id = (select auth.uid()) or public.is_collaborator(id)
         or (is_public and public.can_see_content(owner_id)));

drop policy if exists "collections update collaborator" on public.collections;
create policy "collections update collaborator" on public.collections for update to authenticated
  using (public.is_collaborator(id)) with check (public.is_collaborator(id));

-- Соавтор меняет название, описание, обложку и тему; видимость и владелец остаются за владельцем.
create or replace function public.guard_collection_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (select auth.uid()) is not null and (select auth.uid()) <> old.owner_id then
    new.owner_id := old.owner_id;
    new.is_public := old.is_public;
    new.is_watch_later := old.is_watch_later;
    new.is_watched := old.is_watched;
    new.pin_position := old.pin_position;
    new.created_at := old.created_at;
  end if;
  return new;
end;
$$;
drop trigger if exists guard_collection on public.collections;
create trigger guard_collection before update on public.collections
  for each row execute function public.guard_collection_update();

drop policy if exists "items write own" on public.collection_items;
drop policy if exists "items write editors" on public.collection_items;
create policy "items write editors" on public.collection_items for all to authenticated
  using (public.can_edit_collection(collection_id))
  with check (public.can_edit_collection(collection_id));

create or replace function public.stamp_collection_item() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.added_by := coalesce((select auth.uid()), new.added_by);
  elsif new.added_by is not null then
    new.added_by := old.added_by;
  end if;
  return new;
end;
$$;
drop trigger if exists stamp_item on public.collection_items;
create trigger stamp_item before insert or update on public.collection_items
  for each row execute function public.stamp_collection_item();

alter table public.collection_collaborators enable row level security;
alter table public.collection_invites enable row level security;

drop policy if exists "collaborators read" on public.collection_collaborators;
create policy "collaborators read" on public.collection_collaborators for select to authenticated
  using (public.can_see_collection(collection_id));
drop policy if exists "collaborators pin own" on public.collection_collaborators;
create policy "collaborators pin own" on public.collection_collaborators for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
-- Приглашения закрыты полностью: только через функции ниже.

revoke all on public.collection_collaborators, public.collection_invites from anon, authenticated;
grant select on public.collection_collaborators to authenticated;
grant update (pin_position) on public.collection_collaborators to authenticated;

-- ============ Приглашения ============

create or replace function public.invite_collaborator(p_collection uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid());
begin
  if me is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  -- Блокировка строки: два приглашения подряд не обойдут лимит.
  perform 1 from public.collections c
    where c.id = p_collection and c.owner_id = me and not c.is_watch_later and not c.is_watched
    for update;
  if not found then raise exception 'Not allowed' using errcode = '42501'; end if;
  if not public.are_friends(me, p_user) then raise exception 'Not a friend' using errcode = '42501'; end if;
  if exists (select 1 from public.collection_collaborators where collection_id = p_collection and user_id = p_user)
     or exists (select 1 from public.collection_invites where collection_id = p_collection and invitee_id = p_user)
  then return; end if;
  if (select count(*) from public.collection_collaborators where collection_id = p_collection)
     + (select count(*) from public.collection_invites where collection_id = p_collection) >= 10
  then raise exception 'Co-author limit reached' using errcode = 'check_violation'; end if;

  insert into public.collection_invites (collection_id, invitee_id, inviter_id) values (p_collection, p_user, me);
  delete from public.notifications
    where user_id = p_user and type = 'collab_invite' and collection_id = p_collection;
  perform public.notify(p_user, me, 'collab_invite', null, p_collection, null);
end;
$$;

create or replace function public.cancel_collab_invite(p_collection uuid, p_user uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.collection_invites i using public.collections c
  where i.collection_id = p_collection and i.invitee_id = p_user
    and c.id = i.collection_id and c.owner_id = (select auth.uid());
$$;

-- `false` — приглашения уже нет (отменено или подборка удалена).
create or replace function public.respond_collab_invite(p_collection uuid, p_accept boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); owner uuid;
begin
  delete from public.collection_invites where collection_id = p_collection and invitee_id = me;
  if not found then return false; end if;
  update public.notifications
    set resolution = case when p_accept then 'accepted' else 'declined' end, read_at = coalesce(read_at, now())
    where user_id = me and type = 'collab_invite' and collection_id = p_collection;
  if p_accept then
    insert into public.collection_collaborators (collection_id, user_id) values (p_collection, me)
      on conflict do nothing;
    select c.owner_id into owner from public.collections c where c.id = p_collection;
    perform public.notify(owner, me, 'collab_accepted', null, p_collection, null);
  end if;
  return true;
end;
$$;

-- Владелец убирает соавтора.
create or replace function public.remove_collaborator(p_collection uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid());
begin
  if not exists (select 1 from public.collections where id = p_collection and owner_id = me) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  delete from public.collection_collaborators where collection_id = p_collection and user_id = p_user;
  if found then perform public.notify(p_user, me, 'collab_removed', null, p_collection, null); end if;
end;
$$;

create or replace function public.leave_collection(p_collection uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.collection_collaborators where collection_id = p_collection and user_id = (select auth.uid());
$$;

-- Друзья для экрана приглашения вместе с уже приглашёнными и соавторами.
create or replace function public.collab_candidates(p_collection uuid)
returns table (user_id uuid, username text, display_name text, avatar_path text, state text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.username, p.display_name, p.avatar_path,
         case
           when exists (select 1 from public.collection_collaborators m
                        where m.collection_id = p_collection and m.user_id = p.id) then 'member'
           when exists (select 1 from public.collection_invites i
                        where i.collection_id = p_collection and i.invitee_id = p.id) then 'invited'
           else 'friend'
         end
  from public.profiles p
  where exists (select 1 from public.collections c where c.id = p_collection and c.owner_id = (select auth.uid()))
    and p.id <> (select auth.uid())
    and (public.are_friends((select auth.uid()), p.id)
         or exists (select 1 from public.collection_collaborators m
                    where m.collection_id = p_collection and m.user_id = p.id)
         or exists (select 1 from public.collection_invites i
                    where i.collection_id = p_collection and i.invitee_id = p.id))
  order by p.username;
$$;

-- Блокировка разрывает соавторство и приглашения в обе стороны.
create or replace function public.on_block_collaboration() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.collection_collaborators m using public.collections c
  where c.id = m.collection_id
    and ((c.owner_id = new.blocker_id and m.user_id = new.blocked_id)
      or (c.owner_id = new.blocked_id and m.user_id = new.blocker_id));
  delete from public.collection_invites
  where (inviter_id = new.blocker_id and invitee_id = new.blocked_id)
     or (inviter_id = new.blocked_id and invitee_id = new.blocker_id);
  return new;
end;
$$;
drop trigger if exists block_collaboration on public.blocks;
create trigger block_collaboration after insert on public.blocks
  for each row execute function public.on_block_collaboration();

-- ============ Копии сохранённых коллекций ============

create or replace function public.collection_snapshot(cid uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'title', c.title, 'details', c.details, 'theme_id', c.theme_id, 'cover_poster_path', c.cover_poster_path,
    'items', coalesce((
      select jsonb_agg(jsonb_build_object('media_type', i.media_type, 'tmdb_id', i.tmdb_id)
                       order by i.position, i.added_at, i.id)
      from public.collection_items i where i.collection_id = c.id), '[]'::jsonb))
  from public.collections c where c.id = cid;
$$;

create or replace function public.on_saved_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.auto_sync := false;
  new.author_deleted := false;
  select c.owner_id into new.author_id from public.collections c where c.id = new.collection_id;
  -- Копию получает только тот, кто видит оригинал.
  new.snapshot := case when public.can_see_collection(new.collection_id)
                       then public.collection_snapshot(new.collection_id) end;
  return new;
end;
$$;
drop trigger if exists saved_snapshot on public.saved_collections;
create trigger saved_snapshot before insert on public.saved_collections
  for each row execute function public.on_saved_insert();

-- Уже сохранённые: замораживаем в нынешнем виде (синхронизация по умолчанию выключена).
update public.saved_collections s
set snapshot = public.collection_snapshot(c.id), author_id = c.owner_id
from public.collections c
where c.id = s.collection_id and c.is_public and s.snapshot is null and not s.auto_sync;

-- Удалённая открытая подборка остаётся у сохранивших копией; закрытая исчезает.
create or replace function public.on_collection_delete_saves() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if old.is_public then
    update public.saved_collections
    set snapshot = case when auto_sync then public.collection_snapshot(old.id) else snapshot end,
        auto_sync = false, author_deleted = true
    where collection_id = old.id;
  else
    delete from public.saved_collections where collection_id = old.id;
  end if;
  return old;
end;
$$;
drop trigger if exists freeze_saves on public.collections;
create trigger freeze_saves before delete on public.collections
  for each row execute function public.on_collection_delete_saves();

create or replace function public.set_saved_sync(p_collection uuid, p_on boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.can_see_collection(p_collection) then
    raise exception 'Collection unavailable' using errcode = '42501';
  end if;
  update public.saved_collections
  set auto_sync = p_on,
      snapshot = case when p_on then null else public.collection_snapshot(p_collection) end
  where user_id = (select auth.uid()) and collection_id = p_collection
    -- Повторное «выключить» не должно молча обновить копию.
    and auto_sync <> p_on;
end;
$$;

-- `visible = false` — автор закрыл подборку: копию показывать нельзя.
create or replace function public.my_saved_collections()
returns table (collection_id uuid, saved_at timestamptz, auto_sync boolean, author_deleted boolean,
               author_id uuid, visible boolean, has_updates boolean, snapshot jsonb)
language sql stable security definer set search_path = '' as $$
  select s.collection_id, s.saved_at, s.auto_sync, s.author_deleted, s.author_id,
         v.visible,
         v.visible and not s.auto_sync and not s.author_deleted and s.snapshot is not null
           and s.snapshot is distinct from public.collection_snapshot(s.collection_id),
         case when v.visible and not s.auto_sync and s.snapshot is not null then
           jsonb_set(s.snapshot, '{items}', coalesce((
             select jsonb_agg(e.item || jsonb_build_object('media', jsonb_build_object(
                      'title', m.title, 'year', m.year, 'poster_path', m.poster_path,
                      'runtime', m.runtime, 'genres', m.genres)) order by e.n)
             from jsonb_array_elements(s.snapshot -> 'items') with ordinality as e(item, n)
             join public.media m on m.media_type = e.item ->> 'media_type'
                                and m.tmdb_id = (e.item ->> 'tmdb_id')::integer), '[]'::jsonb))
         end
  from public.saved_collections s
  cross join lateral (
    select case when s.author_deleted
                then not exists (select 1 from public.blocks b
                       where (b.blocker_id = s.author_id and b.blocked_id = s.user_id)
                          or (b.blocker_id = s.user_id and b.blocked_id = s.author_id))
                else public.can_see_collection(s.collection_id) end as visible
  ) v
  where s.user_id = (select auth.uid());
$$;

-- ============ Удаление аккаунта ============

-- Общие подборки переходят самому давнему соавтору; копии остальных подборок удаляются вместе с автором.
create or replace function public.on_profile_delete_collections() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c record; heir record;
begin
  for c in select id from public.collections where owner_id = old.id loop
    select user_id, pin_position into heir from public.collection_collaborators
      where collection_id = c.id order by added_at, user_id limit 1;
    if found then
      delete from public.collection_collaborators where collection_id = c.id and user_id = heir.user_id;
      update public.collections set owner_id = heir.user_id, pin_position = heir.pin_position where id = c.id;
    end if;
  end loop;
  delete from public.saved_collections s
    where s.author_id = old.id
      and not exists (select 1 from public.collections k where k.id = s.collection_id and k.owner_id <> old.id);
  return old;
end;
$$;
drop trigger if exists hand_over_collections on public.profiles;
create trigger hand_over_collections before delete on public.profiles
  for each row execute function public.on_profile_delete_collections();

-- ============ Уведомления ============

-- Приглашения в комнаты тоже попадают в общий список.
create or replace function public.on_room_invite() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not new.declined then
    delete from public.notifications
      where user_id = new.invitee_id and type = 'room_invite' and room_id = new.room_id;
    insert into public.notifications (user_id, actor_id, type, room_id)
      values (new.invitee_id, new.inviter_id, 'room_invite', new.room_id);
  end if;
  return new;
end;
$$;
drop trigger if exists notify_room_invite on public.room_invites;
create trigger notify_room_invite after insert or update on public.room_invites
  for each row execute function public.on_room_invite();

create or replace function public.my_notifications()
returns table (id uuid, type text, created_at timestamptz, read_at timestamptz, resolution text,
               actor_id uuid, username text, display_name text, avatar_path text,
               collection_id uuid, collection_title text, room_id uuid, pending boolean)
language sql stable security definer set search_path = '' as $$
  select n.id, n.type, n.created_at, n.read_at, n.resolution,
         p.id, p.username, p.display_name, p.avatar_path,
         n.collection_id, c.title, n.room_id,
         case n.type
           when 'collab_invite' then exists (select 1 from public.collection_invites i
                 where i.collection_id = n.collection_id and i.invitee_id = n.user_id)
           when 'room_invite' then exists (select 1 from public.room_invites i
                 join public.rooms r on r.id = i.room_id
                 where i.room_id = n.room_id and i.invitee_id = n.user_id and not i.declined
                   and r.status in ('lobby', 'picking') and r.created_at > now() - interval '24 hours')
           else false
         end
  from public.notifications n
  join public.profiles p on p.id = n.actor_id
  left join public.collections c on c.id = n.collection_id
  where n.user_id = (select auth.uid())
    and not exists (select 1 from public.blocks b
          where (b.blocker_id = n.user_id and b.blocked_id = n.actor_id)
             or (b.blocker_id = n.actor_id and b.blocked_id = n.user_id))
  order by n.created_at desc
  limit 100;
$$;

-- ============ Права на функции ============

revoke execute on function
  public.guard_collection_update(), public.stamp_collection_item(), public.on_block_collaboration(),
  public.collection_snapshot(uuid), public.on_saved_insert(), public.on_collection_delete_saves(),
  public.on_profile_delete_collections(), public.on_room_invite()
  from public, anon, authenticated;

revoke execute on function
  public.is_collaborator(uuid), public.can_edit_collection(uuid),
  public.invite_collaborator(uuid, uuid), public.cancel_collab_invite(uuid, uuid),
  public.respond_collab_invite(uuid, boolean), public.remove_collaborator(uuid, uuid),
  public.leave_collection(uuid), public.collab_candidates(uuid),
  public.set_saved_sync(uuid, boolean), public.my_saved_collections(), public.my_notifications()
  from public, anon;

grant execute on function
  public.is_collaborator(uuid), public.can_edit_collection(uuid),
  public.invite_collaborator(uuid, uuid), public.cancel_collab_invite(uuid, uuid),
  public.respond_collab_invite(uuid, boolean), public.remove_collaborator(uuid, uuid),
  public.leave_collection(uuid), public.collab_candidates(uuid),
  public.set_saved_sync(uuid, boolean), public.my_saved_collections(), public.my_notifications()
  to authenticated;
