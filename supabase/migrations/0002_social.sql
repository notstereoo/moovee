-- CineBoard: соцсеть. Выполнять после 0001_init.sql.
-- Лайки, комментарии, репосты, блокировки, уведомления, жалобы, push-токены.

-- ============ Таблицы ============

-- Блокировки: заблокированные не видят содержимое друг друга (см. can_see_content ниже).
create table public.blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index on public.blocks (blocked_id);

create table public.review_likes (
  user_id uuid not null references public.profiles (id) on delete cascade,
  review_id uuid not null references public.reviews (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, review_id)
);
create index on public.review_likes (review_id);

create table public.collection_likes (
  user_id uuid not null references public.profiles (id) on delete cascade,
  collection_id uuid not null references public.collections (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, collection_id)
);
create index on public.collection_likes (collection_id);

-- Комментарии к отзывам; parent_id — ответ на другой комментарий.
create table public.review_comments (
  id uuid primary key default gen_random_uuid(),
  review_id uuid not null references public.reviews (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  parent_id uuid references public.review_comments (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now()
);
create index on public.review_comments (review_id, created_at);

-- Репост чужого отзыва; quote — необязательный комментарий от репостера.
create table public.reposts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  review_id uuid not null references public.reviews (id) on delete cascade,
  quote text check (quote is null or char_length(quote) <= 500),
  created_at timestamptz not null default now(),
  unique (user_id, review_id)
);
create index on public.reposts (review_id);
create index on public.reposts (user_id, created_at desc);

-- Уведомления: создаются триггерами на сервере, клиент только читает и отмечает прочитанными.
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  actor_id uuid not null references public.profiles (id) on delete cascade,
  type text not null check (type in ('follow', 'review_like', 'review_comment', 'repost', 'collection_like')),
  review_id uuid references public.reviews (id) on delete cascade,
  collection_id uuid references public.collections (id) on delete cascade,
  comment_id uuid references public.review_comments (id) on delete cascade,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index on public.notifications (user_id, created_at desc);

-- Жалобы для модерации (требование App Store для UGC): пользователь видит только свои.
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  target_type text not null check (target_type in ('profile', 'review', 'comment', 'collection')),
  target_id uuid not null,
  reason text not null check (reason in ('spam', 'abuse', 'spoiler', 'inappropriate', 'other')),
  details text not null default '' check (char_length(details) <= 500),
  status text not null default 'open' check (status in ('open', 'resolved', 'dismissed')),
  created_at timestamptz not null default now()
);

-- Токены push-уведомлений устройств.
create table public.device_tokens (
  user_id uuid not null references public.profiles (id) on delete cascade,
  token text not null,
  platform text not null default 'ios',
  created_at timestamptz not null default now(),
  primary key (user_id, token)
);

-- ============ Функции видимости ============

-- Блокировки учитываются в одну и в другую сторону.
create or replace function public.can_see_content(owner uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select owner = (select auth.uid())
    or (
      not coalesce((select is_private from public.profiles where id = owner), true)
      and not exists (
        select 1 from public.blocks b
        where (b.blocker_id = owner and b.blocked_id = (select auth.uid()))
           or (b.blocker_id = (select auth.uid()) and b.blocked_id = owner)
      )
    );
$$;

create or replace function public.can_see_review(rid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.reviews r where r.id = rid and public.can_see_content(r.author_id)
  );
$$;

-- ============ Уведомления (триггеры) ============

create or replace function public.notify(
  p_user uuid, p_actor uuid, p_type text, p_review uuid, p_collection uuid, p_comment uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user is null or p_user = p_actor then return; end if;
  insert into public.notifications (user_id, actor_id, type, review_id, collection_id, comment_id)
  values (p_user, p_actor, p_type, p_review, p_collection, p_comment);
end;
$$;

create or replace function public.on_follow() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.notify(new.followee_id, new.follower_id, 'follow', null, null, null);
  return new;
end;
$$;
create trigger notify_follow after insert on public.follows
  for each row execute function public.on_follow();

create or replace function public.on_review_like() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.notify(
    (select author_id from public.reviews where id = new.review_id),
    new.user_id, 'review_like', new.review_id, null, null);
  return new;
end;
$$;
create trigger notify_review_like after insert on public.review_likes
  for each row execute function public.on_review_like();

create or replace function public.on_collection_like() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.notify(
    (select owner_id from public.collections where id = new.collection_id),
    new.user_id, 'collection_like', null, new.collection_id, null);
  return new;
end;
$$;
create trigger notify_collection_like after insert on public.collection_likes
  for each row execute function public.on_collection_like();

create or replace function public.on_review_comment() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.notify(
    (select author_id from public.reviews where id = new.review_id),
    new.author_id, 'review_comment', new.review_id, null, new.id);
  return new;
end;
$$;
create trigger notify_review_comment after insert on public.review_comments
  for each row execute function public.on_review_comment();

create or replace function public.on_repost() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.notify(
    (select author_id from public.reviews where id = new.review_id),
    new.user_id, 'repost', new.review_id, null, null);
  return new;
end;
$$;
create trigger notify_repost after insert on public.reposts
  for each row execute function public.on_repost();

-- ============ RLS ============

alter table public.blocks enable row level security;
alter table public.review_likes enable row level security;
alter table public.collection_likes enable row level security;
alter table public.review_comments enable row level security;
alter table public.reposts enable row level security;
alter table public.notifications enable row level security;
alter table public.reports enable row level security;
alter table public.device_tokens enable row level security;

-- blocks: видит и меняет только тот, кто блокирует
create policy "blocks own" on public.blocks for all to authenticated
  using (blocker_id = (select auth.uid())) with check (blocker_id = (select auth.uid()));

-- лайки: видны, если виден сам отзыв/подборка; ставить и снимать — только свои
create policy "review likes read" on public.review_likes for select to authenticated
  using (public.can_see_review(review_id));
create policy "review likes insert" on public.review_likes for insert to authenticated
  with check (user_id = (select auth.uid()) and public.can_see_review(review_id));
create policy "review likes delete" on public.review_likes for delete to authenticated
  using (user_id = (select auth.uid()));

create policy "collection likes read" on public.collection_likes for select to authenticated
  using (public.can_see_collection(collection_id));
create policy "collection likes insert" on public.collection_likes for insert to authenticated
  with check (user_id = (select auth.uid()) and public.can_see_collection(collection_id));
create policy "collection likes delete" on public.collection_likes for delete to authenticated
  using (user_id = (select auth.uid()));

-- комментарии: видны с отзывом; пишет любой, кто видит отзыв; удаляет автор комментария или автор отзыва
create policy "comments read" on public.review_comments for select to authenticated
  using (public.can_see_review(review_id));
create policy "comments insert" on public.review_comments for insert to authenticated
  with check (author_id = (select auth.uid()) and public.can_see_review(review_id));
create policy "comments update own" on public.review_comments for update to authenticated
  using (author_id = (select auth.uid())) with check (author_id = (select auth.uid()));
create policy "comments delete" on public.review_comments for delete to authenticated
  using (
    author_id = (select auth.uid())
    or exists (select 1 from public.reviews r where r.id = review_id and r.author_id = (select auth.uid()))
  );

-- репосты: видны, если виден профиль репостера и сам отзыв; репостить можно только видимые чужие отзывы
create policy "reposts read" on public.reposts for select to authenticated
  using (public.can_see_content(user_id) and public.can_see_review(review_id));
create policy "reposts insert" on public.reposts for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and public.can_see_review(review_id)
    and not exists (select 1 from public.reviews r where r.id = review_id and r.author_id = (select auth.uid()))
  );
create policy "reposts delete own" on public.reposts for delete to authenticated
  using (user_id = (select auth.uid()));

-- уведомления: читать, отмечать прочитанными и удалять — только свои; создавать клиент не может
create policy "notifications read own" on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));
create policy "notifications update own" on public.notifications for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "notifications delete own" on public.notifications for delete to authenticated
  using (user_id = (select auth.uid()));

-- жалобы: подать и посмотреть свои
create policy "reports insert" on public.reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));
create policy "reports read own" on public.reports for select to authenticated
  using (reporter_id = (select auth.uid()));

create policy "device tokens own" on public.device_tokens for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- ============ Права API ============

grant select, insert, delete on
  public.blocks, public.review_likes, public.collection_likes, public.reposts, public.device_tokens
  to authenticated;
grant select, insert, update, delete on public.review_comments to authenticated;
grant select, delete on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;
grant select, insert on public.reports to authenticated;

grant execute on function public.can_see_review(uuid) to authenticated;
revoke execute on function
  public.notify(uuid, uuid, text, uuid, uuid, uuid),
  public.on_follow(), public.on_review_like(), public.on_collection_like(),
  public.on_review_comment(), public.on_repost()
  from public, anon, authenticated;
