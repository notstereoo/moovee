-- Novistar: ленты и постов в приложении больше нет. Убираем их таблицы и всё, что с ними связано.
-- Остаются: оценки и отзывы, лайки и комментарии отзывов и подборок, подборки.
-- ВНИМАНИЕ: удаляет данные безвозвратно (посты, лайки и комментарии постов, репосты).
-- Веб-клиент (web/) пока использует ленту: страницы feed и кнопка публикации перестанут работать.
-- Выполнять после 0010_engagement.sql.

-- Жалобы на посты теряют смысл.
delete from public.reports where target_type = 'post';
alter table public.reports drop constraint if exists reports_target_type_check;
alter table public.reports add constraint reports_target_type_check
  check (target_type in ('profile', 'review', 'comment', 'collection'));

drop table if exists public.post_comments cascade;
drop table if exists public.post_likes cascade;
drop table if exists public.posts cascade;

-- Старые репосты отзывов (0002) заменены постами, а теперь и они не нужны.
drop table if exists public.reposts cascade;
drop function if exists public.on_repost();
delete from public.notifications where type = 'repost';
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (type in ('follow', 'review_like', 'review_comment', 'collection_like'));
