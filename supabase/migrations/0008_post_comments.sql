-- Novistar: комментарии к постам и жалобы на посты.
-- Выполнять после 0007_posts.sql.

create table public.post_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 500),
  created_at timestamptz not null default now()
);
create index on public.post_comments (post_id, created_at);

alter table public.post_comments enable row level security;

-- Комментарий виден, если виден пост и автор комментария (учитываются закрытые профили и блокировки).
create policy "post comments read" on public.post_comments for select to authenticated
  using (public.can_see_content(author_id)
    and exists (select 1 from public.posts p where p.id = post_id and public.can_see_content(p.author_id)));
create policy "post comments insert own" on public.post_comments for insert to authenticated
  with check (author_id = (select auth.uid())
    and exists (select 1 from public.posts p where p.id = post_id and public.can_see_content(p.author_id)));
-- Удалить может автор комментария или автор поста.
create policy "post comments delete" on public.post_comments for delete to authenticated
  using (author_id = (select auth.uid())
    or exists (select 1 from public.posts p where p.id = post_id and p.author_id = (select auth.uid())));

grant select, insert, delete on public.post_comments to authenticated;

-- Жалобы на посты (таблица reports создана в 0002).
alter table public.reports drop constraint reports_target_type_check;
alter table public.reports add constraint reports_target_type_check
  check (target_type in ('profile', 'review', 'comment', 'collection', 'post'));
