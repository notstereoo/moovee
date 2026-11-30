-- Любимые актёры и режиссёры теперь упорядочиваются вручную по `position` (0 — первый).
-- Раньше список показывали по дате добавления (новые сверху), а `position` писали «в конец»:
-- перенумеруем существующие строки так, чтобы порядок на экране не изменился.
update public.favorite_actors fa set position = ranked.pos
from (
  select user_id, person_id, row_number() over (partition by user_id order by added_at desc) - 1 as pos
  from public.favorite_actors
) ranked
where fa.user_id = ranked.user_id and fa.person_id = ranked.person_id;

update public.favorite_directors fd set position = ranked.pos
from (
  select user_id, person_id, row_number() over (partition by user_id order by added_at desc) - 1 as pos
  from public.favorite_directors
) ranked
where fd.user_id = ranked.user_id and fd.person_id = ranked.person_id;
