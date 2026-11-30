-- Лимиты: по 10 любимых актёров и режиссёров (триггеры снимала 0004) и до 100 фильмов в обычной подборке.
-- «Watch later» и «Watched» без ограничений.
drop trigger if exists limit_favorite_actors on public.favorite_actors;
drop trigger if exists limit_favorite_directors on public.favorite_directors;
create trigger limit_favorite_actors before insert on public.favorite_actors
  for each row execute function public.enforce_favorites_limit(10);
create trigger limit_favorite_directors before insert on public.favorite_directors
  for each row execute function public.enforce_favorites_limit(10);

create or replace function public.enforce_collection_items_limit()
returns trigger language plpgsql set search_path = '' as $$
declare n integer; system_list boolean;
begin
  select (is_watch_later or is_watched) into system_list from public.collections where id = new.collection_id;
  if coalesce(system_list, false) then return new; end if;
  select count(*) into n from public.collection_items where collection_id = new.collection_id;
  if n >= 100 then
    raise exception 'Collection limit reached (100)' using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

drop trigger if exists limit_collection_items on public.collection_items;
create trigger limit_collection_items before insert on public.collection_items
  for each row execute function public.enforce_collection_items_limit();
