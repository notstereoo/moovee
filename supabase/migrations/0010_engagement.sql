-- Novistar: комментарии к подборкам. Лайки подборок и отзывов, комментарии к отзывам и репосты (посты с пометкой
-- «репост», таблица posts) используют уже созданные таблицы. Выполнять после 0009_post_topics.sql.

create table public.collection_comments (
  id uuid primary key default gen_random_uuid(),
  collection_id uuid not null references public.collections (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 500),
  created_at timestamptz not null default now()
);
create index on public.collection_comments (collection_id, created_at);

alter table public.collection_comments enable row level security;

-- Видны вместе с подборкой (закрытые подборки и блокировки учитываются функцией can_see_collection).
create policy "collection comments read" on public.collection_comments for select to authenticated
  using (public.can_see_content(author_id) and public.can_see_collection(collection_id));
create policy "collection comments insert own" on public.collection_comments for insert to authenticated
  with check (author_id = (select auth.uid()) and public.can_see_collection(collection_id));
-- Удалить может автор комментария или владелец подборки.
create policy "collection comments delete" on public.collection_comments for delete to authenticated
  using (author_id = (select auth.uid())
    or exists (select 1 from public.collections c where c.id = collection_id and c.owner_id = (select auth.uid())));

grant select, insert, delete on public.collection_comments to authenticated;

-- Уведомление владельцу о комментарии добавится вместе с уведомлениями.
