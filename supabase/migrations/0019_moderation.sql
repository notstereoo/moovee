-- Novistar: блокировка пользователей действует на сервере. Выполнять после 0018. Повторный запуск безопасен.
-- Таблицы blocks и reports созданы в 0002.

-- Блокировка рвёт подписки в обе стороны.
create or replace function public.on_block_unfollow() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.follows
  where (follower_id = new.blocker_id and followee_id = new.blocked_id)
     or (follower_id = new.blocked_id and followee_id = new.blocker_id);
  return new;
end;
$$;
revoke execute on function public.on_block_unfollow() from public, anon, authenticated;

drop trigger if exists block_unfollow on public.blocks;
create trigger block_unfollow after insert on public.blocks
  for each row execute function public.on_block_unfollow();

-- Есть ли блокировка между мной и этим человеком (в любую сторону).
-- security definer: чужие строки blocks вызывающему не видны.
create or replace function public.is_blocked_with(other uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.blocks b
    where (b.blocker_id = other and b.blocked_id = (select auth.uid()))
       or (b.blocker_id = (select auth.uid()) and b.blocked_id = other)
  );
$$;
revoke execute on function public.is_blocked_with(uuid) from public, anon;
grant execute on function public.is_blocked_with(uuid) to authenticated;

-- Заново подписаться нельзя, пока действует блокировка.
drop policy if exists "follows not blocked" on public.follows;
create policy "follows not blocked" on public.follows as restrictive for insert to authenticated
  with check (not public.is_blocked_with(followee_id));

-- Комментарии заблокированных не видны и под чужими отзывами и подборками.
drop policy if exists "comments not blocked" on public.review_comments;
create policy "comments not blocked" on public.review_comments as restrictive for select to authenticated
  using (not public.is_blocked_with(author_id));

drop policy if exists "collection comments not blocked" on public.collection_comments;
create policy "collection comments not blocked" on public.collection_comments as restrictive for select to authenticated
  using (not public.is_blocked_with(author_id));
