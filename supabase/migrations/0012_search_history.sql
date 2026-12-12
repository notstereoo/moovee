-- Novistar: история поиска на сервере, чтобы она совпадала на всех устройствах аккаунта.
-- Выполнять после 0010_engagement.sql. Не зависит от 0011.

create table public.search_history (
  user_id uuid not null references public.profiles (id) on delete cascade,
  item_id text not null,                       -- «title-603-», «person-287-», «user-0-<uuid>»
  kind text not null check (kind in ('title', 'person', 'user')),
  number integer not null default 0,
  ref_user_id uuid,                            -- для kind = 'user'; без внешнего ключа: аккаунт могут удалить
  name text not null check (char_length(name) <= 200),
  detail text check (char_length(detail) <= 200),
  image_path text check (char_length(image_path) <= 300),
  searched_at timestamptz not null default now(),
  primary key (user_id, item_id)
);
create index on public.search_history (user_id, searched_at desc);

alter table public.search_history enable row level security;

-- Видна и меняется только владельцем.
create policy "search history own" on public.search_history for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

grant select, insert, update, delete on public.search_history to authenticated;

-- Хранится не больше 20 последних записей на пользователя (как в приложении).
create function public.trim_search_history() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from public.search_history h
  where h.user_id = new.user_id
    and (h.user_id, h.item_id) in (
      select user_id, item_id from public.search_history
      where user_id = new.user_id order by searched_at desc offset 20);
  return null;
end $$;

create trigger search_history_trim after insert or update on public.search_history
  for each row execute function public.trim_search_history();
