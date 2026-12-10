-- Разрешаем обновлять кэш TMDB (постеры/метаданные).
-- Раньше был только INSERT → фильмы без постера навсегда оставались без картинки.

create policy "media update"
  on public.media
  for update
  to authenticated
  using (true)
  with check (true);
