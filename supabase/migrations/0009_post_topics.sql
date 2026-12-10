-- Novistar: посты про фильм или сериал (kind = 'topic'). Выполнять после 0008_post_comments.sql.
-- В payload такого поста лежит {"movie": {...}}; ref_id — случайный, чтобы про один фильм можно было писать много раз.

alter table public.posts drop constraint if exists posts_kind_check;
alter table public.posts add constraint posts_kind_check check (kind in ('collection', 'review', 'topic'));
