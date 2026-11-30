-- CineBoard: посты социальной ленты (опубликованные подборки и отзывы) и лайки постов.
-- Выполнять после 0006_limits.sql.
-- Пост хранит снимок содержимого (payload) на момент публикации, поэтому не зависит от
-- того, лежат ли сами подборки и отзывы на сервере.

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('collection', 'review')),
  -- Id подборки или отзыва: повторная публикация обновляет тот же пост.
  ref_id uuid not null,
  caption text not null default '' check (char_length(caption) <= 280),
  -- {"collection": {...}} или {"review": {...}}
  payload jsonb not null,
  created_at timestamptz not null default now(),
  unique (author_id, kind, ref_id)
);
create index on public.posts (created_at desc);
create index on public.posts (author_id, created_at desc);

create table public.post_likes (
  user_id uuid not null references public.profiles (id) on delete cascade,
  post_id uuid not null references public.posts (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, post_id)
);
create index on public.post_likes (post_id);

alter table public.posts enable row level security;
alter table public.post_likes enable row level security;

-- Видны посты открытых профилей (и свои); блокировки учитывает can_see_content.
create policy "posts read" on public.posts for select to authenticated
  using (public.can_see_content(author_id));
create policy "posts insert own" on public.posts for insert to authenticated
  with check (author_id = (select auth.uid()));
create policy "posts update own" on public.posts for update to authenticated
  using (author_id = (select auth.uid())) with check (author_id = (select auth.uid()));
create policy "posts delete own" on public.posts for delete to authenticated
  using (author_id = (select auth.uid()));

create policy "post likes read" on public.post_likes for select to authenticated
  using (exists (select 1 from public.posts p where p.id = post_id and public.can_see_content(p.author_id)));
create policy "post likes insert own" on public.post_likes for insert to authenticated
  with check (user_id = (select auth.uid())
    and exists (select 1 from public.posts p where p.id = post_id and public.can_see_content(p.author_id)));
create policy "post likes delete own" on public.post_likes for delete to authenticated
  using (user_id = (select auth.uid()));

-- Права ролей на таблицы (RLS выше ограничивает строки).
grant select, insert, update, delete on public.posts to authenticated;
grant select, insert, delete on public.post_likes to authenticated;
