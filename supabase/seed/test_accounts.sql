-- Novistar: тестовые аккаунты (ник заканчивается на _test008, имя на «test.008»).
-- Как запустить: Supabase → SQL Editor → вставить весь файл, заменить CHANGE_ME на свой пароль → Run.
-- Пароль общий для всех тестовых аккаунтов, в репозиторий его не сохраняйте. Требуются миграции 0001–0007.
-- Повторный запуск ничего не дублирует. Удалить всё: см. строку в конце файла.
do $seed$
declare
  test_password text := 'CHANGE_ME';
  u uuid;
begin
  if test_password = 'CHANGE_ME' or char_length(test_password) < 8 then
    raise exception 'Впишите свой пароль (от 8 символов) вместо CHANGE_ME';
  end if;

  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 335984, 'Blade Runner 2049', '2017', '/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg', '/gNdLJU9TxrpGx4dkZidjys3fyy0.jpg', 164, 'Science Fiction|Drama') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 64690, 'Drive', '2011', '/602vevIURmpDfzbnv5Ubi6wIkQm.jpg', '/hoyAALgfmjMEK7O1wZ4r8wT91RP.jpg', 100, 'Drama|Thriller|Crime') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 152601, 'Her', '2013', '/eCOtqtfvn7mxGl6nfmq4b1exJRc.jpg', '/1YnZchmaGc8dchgRPDpR1KGrixA.jpg', 126, 'Romance|Science Fiction|Drama') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 78, 'Blade Runner', '1982', '/63N9uy8nd9j7Eog2axPQ8lbr3Wj.jpg', '/2spEHYDcyE9r9mS7AFEscfKVDzO.jpg', 118, 'Science Fiction|Drama|Thriller') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 694, 'The Shining', '1980', '/uAR0AWqhQL1hQa69UDEbb2rE5Wx.jpg', '/AdKA2F1SzYPhSZdEbjH1Zh75UVQ.jpg', 144, 'Horror|Thriller') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 493922, 'Hereditary', '2018', '/4GFPuL14eXi66V96xBWY73Y9PfR.jpg', '/pS9Aub8MPyQbENblGD8mHeaqMuv.jpg', 128, 'Horror|Mystery|Thriller') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 419430, 'Get Out', '2017', '/tFXcEccSQMf3lfhfXKSU9iRBpa3.jpg', '/bBQHALHRAaaORlPNXv7fNcRXYdx.jpg', 104, 'Mystery|Thriller|Horror') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 138843, 'The Conjuring', '2013', '/wVYREutTvI2tmxr6ujrHT704wGF.jpg', '/ecKQlAEG95k62SMGhvX83oEqANK.jpg', 112, 'Horror|Thriller') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 157336, 'Interstellar', '2014', '/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg', '/8sNiAPPYU14PUepFNeSNGUTiHW.jpg', 169, 'Adventure|Drama|Science Fiction') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 27205, 'Inception', '2010', '/ljsZTbVsrQSqZgWeep2B1QiDKuh.jpg', '/8ZTVqvKDQ8emSGUEMjsS4yHAwrp.jpg', 148, 'Action|Science Fiction|Crime') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 155, 'The Dark Knight', '2008', '/qJ2tW6WMUDux911r6m7haRef0WH.jpg', '/cfT29Im5VDvjE0RpyKOSdCKZal7.jpg', 152, 'Action|Thriller|Crime') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 872585, 'Oppenheimer', '2023', '/8Gxv8gSFCU0XGDykEGv7zR1n2ua.jpg', '/neeNHeXjMF5fXoCJRsOmkNGC7q.jpg', 181, 'Drama|History|War') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 238, 'The Godfather', '1972', '/3bhkrj58Vtu7enYsRolD1fZdja1.jpg', '/ejdD20cdHNFAYAN2DlqPToXKyzx.jpg', 175, 'Drama|Crime') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 680, 'Pulp Fiction', '1994', '/vQWk5YBFWF4bZaofAbv0tShwBvQ.jpg', '/suaEOtk1N1sgg2MTM7oZd2cfVp3.jpg', 154, 'Thriller|Crime|Comedy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 769, 'GoodFellas', '1990', '/9OkCLM73MIU2CrKZbqiT8Ln1wY2.jpg', '/6qgSKYgkHLL0vAVbsqRfo8KmZgL.jpg', 145, 'Drama|Crime') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 807, 'Se7en', '1995', '/191nKfP0ehp3uIvWqgPbFmI4lv9.jpg', '/jwBs4djVIe9Kz3Vu9rsI9aEEKWU.jpg', 127, 'Crime|Mystery|Thriller') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 129, 'Spirited Away', '2001', '/jUo8cNmU400WtZiJss45HNXlQ2e.jpg', '/mSDsSDwaP3E7dEfUPWy4J0djt4O.jpg', 125, 'Animation|Family|Fantasy|Adventure') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 4935, 'Howl''s Moving Castle', '2004', '/13kOl2v0nD2OLbVSHnHk8GUFEhO.jpg', '/nv5wwZou159v5OC61i4ElR7OqyY.jpg', 119, 'Fantasy|Animation|Adventure') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 354912, 'Coco', '2017', '/6Ryitt95xrO8KXuqRGm1fUuNwqF.jpg', '/g7CHF8gTLGooTbP4GznIGwaqAGL.jpg', 105, 'Family|Animation|Music|Adventure') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 150540, 'Inside Out', '2015', '/2H1TmgdfNtsKlU9jKdeNyYL5y8T.jpg', '/jJKZaTBNenlFclQyjrnvzkRmvWE.jpg', 95, 'Animation|Family|Adventure|Drama|Comedy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 313369, 'La La Land', '2016', '/uDO8zWDhfWwoFdKS4fzkUJt0Rf0.jpg', '/nlPCdZlHtRNcF6C9hzUH4ebmV1w.jpg', 129, 'Comedy|Drama|Romance') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 194, 'Amélie', '2001', '/nSxDa3M9aMvGVLoItzWTepQ5h5d.jpg', '/6n53UI4mX9QMfe2S0Pgt8mGebY1.jpg', 122, 'Comedy|Romance') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 38, 'Eternal Sunshine of the Spotless Mind', '2004', '/5MwkWH9tYHv3mV9OdYTMR5qreIz.jpg', '/95qi5TJMIBI5VzWHia88Pbrye7Z.jpg', 108, 'Science Fiction|Drama|Romance') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 122906, 'About Time', '2013', '/ls6zswrOZVhCXQBh96DlbnLBajM.jpg', '/einbto9qLXFx9QXxEHylaxDbKPx.jpg', 123, 'Drama|Romance|Fantasy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 76341, 'Mad Max: Fury Road', '2015', '/ulcAi4dKpAjHwYGS08vNyx9H6I9.jpg', '/uT895WNwm0aIJRtGizcQhrejWUo.jpg', 121, 'Action|Adventure|Science Fiction') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 245891, 'John Wick', '2014', '/wXqWR7dHncNRbxoEGybEy7QTe9h.jpg', '/ff2ti5DkA9UYLzyqhQfI2kZqEuh.jpg', 101, 'Action|Thriller') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 562, 'Die Hard', '1988', '/7Bjd8kfmDSOzpmhySpEhkUyK2oH.jpg', '/bvk2AAH64lP2YZs02Q3jskfHT8j.jpg', 132, 'Action|Thriller') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 603, 'The Matrix', '1999', '/dXNAPwY7VrqMAo51EKhhCJfaGb5.jpg', '/tlm8UkiQsitc8rSuIAscQDCnP8d.jpg', 136, 'Action|Science Fiction') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 857, 'Saving Private Ryan', '1998', '/uqx37cS8cpHg8U35f9U5IBlrCV3.jpg', '/rW2xRFlJRbTnBJlQTSjQmjevIwb.jpg', 169, 'War|Drama|History') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 530915, '1917', '2019', '/iZf0KyrE25z1sage4SYFLCCrMi9.jpg', '/2lBOQK06tltt8SQaswgb8d657Mv.jpg', 119, 'War|Drama|History') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 374720, 'Dunkirk', '2017', '/b4Oe15CGLL61Ped0RAS9JpqdmCt.jpg', '/pTwF9hLkqAtuOqXMdOyPwz4AgnI.jpg', 107, 'War|Action|History') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 424, 'Schindler''s List', '1993', '/sF1U4EUQS8YHUYjNl3pMGNIQyr0.jpg', '/zb6fM1CX41D9rF9hdgclu0peUmy.jpg', 195, 'Drama|History|War') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('tv', 1396, 'Breaking Bad', '2008', '/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg', '/tsRy63Mu5cu8etL1X7ZLyf7UP1M.jpg', null, 'Drama|Crime') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('tv', 87108, 'Chernobyl', '2019', '/hlLXt2tOPT6RRnjiUmoxyG1LTFi.jpg', '/900tHlUYUkp7Ol04XFSoAaEIXcT.jpg', null, 'Drama') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('tv', 95396, 'Severance', '2022', '/pPHpeI2X1qEd1CS1SeyrdhZ4qnT.jpg', '/ixgFmf1X59PUZam2qbAfskx2gQr.jpg', null, 'Drama|Mystery|Sci-Fi & Fantasy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('tv', 2316, 'The Office', '2005', '/dg9e5fPRRId8PoBE0F6jl5y85Eu.jpg', '/bY2J2Jq8rSrKm5xCFtzYzqFh44o.jpg', null, 'Comedy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('tv', 8592, 'Parks and Recreation', '2009', '/5IOj62y2Eb2ngyYmEn1IJ7bFhzH.jpg', '/v7FPlZuuwJZ6YwJggf3Jx5pZNAz.jpg', 22, 'Comedy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('tv', 1668, 'Friends', '1994', '/2koX1xLkpTQM4IZebYvKysFW1Nh.jpg', '/l0qVZIpXtIo7km9u5Yqh0nKPOr5.jpg', null, 'Comedy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 120, 'The Lord of the Rings: The Fellowship of the Ring', '2001', '/6oom5QYQ2yQTMJIbnvbkBL9cHo6.jpg', '/oiwc338EoBgS4sEI2ixAny4KQKg.jpg', 179, 'Adventure|Fantasy|Action') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 121, 'The Lord of the Rings: The Two Towers', '2002', '/5VTN0pR8gcqV3EPUHHfMGnJYN9L.jpg', '/6G73mNyooWAEQTpckPSnFxFoNmc.jpg', 179, 'Adventure|Fantasy|Action') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 122, 'The Lord of the Rings: The Return of the King', '2003', '/rCzpDGLbOoPwLjy3OAm5NUPOTrC.jpg', '/ctiw6FZK4N36LmkjSklWEbuvlq9.jpg', 201, 'Adventure|Fantasy|Action') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 671, 'Harry Potter and the Philosopher''s Stone', '2001', '/wuMc08IPKEatf9rnMNXvIDxqP4W.jpg', '/lvOLivVeX3DVVcwfVkxKf0R22D8.jpg', 152, 'Adventure|Fantasy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 8363, 'Superbad', '2007', '/ek8e8txUyUwd2BNqj6lFEerJfbq.jpg', '/coru98UcFBzJIU7bxZguxaePgu0.jpg', 113, 'Comedy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 18785, 'The Hangover', '2009', '/A0uS9rHR56FeBtpjVki16M5xxSW.jpg', '/iuRVt8tFiXDPGgzavhuSa3QHRxD.jpg', 100, 'Comedy') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 120467, 'The Grand Budapest Hotel', '2014', '/eWdyYQreja6JGCzqHWXpWHDrrPo.jpg', '/xHDynIimfsgj0ZOs0j5ma8v1vmM.jpg', 100, 'Comedy|Drama') on conflict do nothing;
  insert into public.media (media_type, tmdb_id, title, year, poster_path, backdrop_path, runtime, genres) values ('movie', 105, 'Back to the Future', '1985', '/vN5B5WgYscRGcQpVhHl6p9DDTP0.jpg', '/5bzPWQ2dFUl2aZKkp7ILJVVkRed.jpg', 116, 'Adventure|Comedy|Science Fiction') on conflict do nothing;
  insert into public.people (person_id, name, profile_path, known_for_department) values (1245, 'Scarlett Johansson', '/xCr7ahGmwxQEjYNDXR09QfXWgEz.jpg', 'Acting') on conflict do nothing;
  insert into public.people (person_id, name, profile_path, known_for_department) values (17419, 'Bryan Cranston', '/kNyTXGkiSP8W4Gs60hF7UoxZnWN.jpg', 'Acting') on conflict do nothing;
  insert into public.people (person_id, name, profile_path, known_for_department) values (138, 'Quentin Tarantino', '/1gjcpAa99FAOWGnrUvHEXXsRs7o.jpg', 'Directing') on conflict do nothing;
  insert into public.people (person_id, name, profile_path, known_for_department) values (6193, 'Leonardo DiCaprio', '/wo2hJpn04vbtmh0B9utCFdsQhxM.jpg', 'Acting') on conflict do nothing;
  insert into public.people (person_id, name, profile_path, known_for_department) values (2524, 'Tom Hardy', '/d81K0RH8UX7tZj49tZaQhZ9ewH.jpg', 'Acting') on conflict do nothing;
  insert into public.people (person_id, name, profile_path, known_for_department) values (525, 'Christopher Nolan', '/7ROU8J8CymyVMotrNqDAkLNyTTV.jpg', 'Directing') on conflict do nothing;
  insert into public.people (person_id, name, profile_path, known_for_department) values (1032, 'Martin Scorsese', '/g3DjfKsgZQWZiw30I20hZVk1oMX.jpg', 'Directing') on conflict do nothing;
  insert into public.people (person_id, name, profile_path, known_for_department) values (7467, 'David Fincher', '/tpEczFclQZeKAiCeKZZ0adRvtfz.jpg', 'Directing') on conflict do nothing;

  -- anna_test008
  u := 'b6a56d48-7626-5ef7-916c-617123a803fb';
  if not exists (select 1 from auth.users where id = u) then
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new)
    values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', 'anna.test008@example.com',
      extensions.crypt(test_password, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{"username":"anna_test008"}', now(), now(), '', '', '', '');
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', 'anna.test008@example.com'), 'email', now(), now(), now());
  end if;
  update public.profiles set display_name = 'Anna test.008', bio = 'Test account. Neon, rain and slow cinema.', banner_media_type = 'movie', banner_tmdb_id = 335984, banner_backdrop = '/gNdLJU9TxrpGx4dkZidjys3fyy0.jpg', banner_poster = '/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg', banner_title = 'Blade Runner 2049' where id = u;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 335984, 0) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 64690, 1) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 493922, 2) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 694, 3) on conflict do nothing;
  insert into public.favorite_actors (user_id, person_id, position) values (u, 1245, 0) on conflict do nothing;
  insert into public.favorite_actors (user_id, person_id, position) values (u, 17419, 1) on conflict do nothing;
  insert into public.favorite_directors (user_id, person_id, position) values (u, 138, 0) on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('88a44b4a-961d-59a7-8593-d04fb20ed78e', u, 'Neon and rain', 'Cyberpunk and city melancholy.', true, 'plum', now() - interval '2 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('a9b588a7-94ca-5291-b192-ba2b7a906a9b', '88a44b4a-961d-59a7-8593-d04fb20ed78e', 'movie', 335984, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('1ae89030-6f30-5061-a602-44e4cb80705e', '88a44b4a-961d-59a7-8593-d04fb20ed78e', 'movie', 64690, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('b5d40f4b-10bf-5aa4-8d9a-89074901c95f', '88a44b4a-961d-59a7-8593-d04fb20ed78e', 'movie', 152601, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('22d2cc93-5355-577e-8243-81a3c83b0d9a', '88a44b4a-961d-59a7-8593-d04fb20ed78e', 'movie', 78, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', '88a44b4a-961d-59a7-8593-d04fb20ed78e', 'Start with Drive.', '{"collection": {"collectionID": "88A44B4A-961D-59A7-8593-D04FB20ED78E", "title": "Neon and rain", "details": "Cyberpunk and city melancholy.", "themeID": "plum", "posterPaths": ["/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg", "/602vevIURmpDfzbnv5Ubi6wIkQm.jpg", "/eCOtqtfvn7mxGl6nfmq4b1exJRc.jpg", "/63N9uy8nd9j7Eog2axPQ8lbr3Wj.jpg"], "filmCount": 4}}'::jsonb, now() - interval '2 hours') on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('9af5e0a0-05d8-5914-a7ea-f9d27ccc1558', u, 'Horror that lingers', 'Quiet dread, no cheap jumps.', true, 'ember', now() - interval '5 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('d1eaf652-c6b4-5cda-935d-4803b43c7445', '9af5e0a0-05d8-5914-a7ea-f9d27ccc1558', 'movie', 694, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('2edc7c11-ada0-5d14-8282-7cdcf33390c8', '9af5e0a0-05d8-5914-a7ea-f9d27ccc1558', 'movie', 493922, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('abd16bdd-ad76-5cf5-b2ab-34ff97d4b51b', '9af5e0a0-05d8-5914-a7ea-f9d27ccc1558', 'movie', 419430, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('6103665a-92bd-5843-8482-5162b4effc77', '9af5e0a0-05d8-5914-a7ea-f9d27ccc1558', 'movie', 138843, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', '9af5e0a0-05d8-5914-a7ea-f9d27ccc1558', 'Do not watch alone.', '{"collection": {"collectionID": "9AF5E0A0-05D8-5914-A7EA-F9D27CCC1558", "title": "Horror that lingers", "details": "Quiet dread, no cheap jumps.", "themeID": "ember", "posterPaths": ["/uAR0AWqhQL1hQa69UDEbb2rE5Wx.jpg", "/4GFPuL14eXi66V96xBWY73Y9PfR.jpg", "/tFXcEccSQMf3lfhfXKSU9iRBpa3.jpg", "/wVYREutTvI2tmxr6ujrHT704wGF.jpg"], "filmCount": 4}}'::jsonb, now() - interval '5 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 335984, 9, now() - interval '8 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('e9848048-93ca-56e4-b03d-05b944598a32', u, 'movie', 335984, 'Every frame belongs on a wall.', now() - interval '8 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', 'e9848048-93ca-56e4-b03d-05b944598a32', '', '{"review": {"reviewID": "E9848048-93CA-56E4-B03D-05B944598A32", "movieID": 335984, "title": "Blade Runner 2049", "year": "2017", "posterPath": "/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg", "rating": 9, "text": "Every frame belongs on a wall."}}'::jsonb, now() - interval '8 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 64690, 8, now() - interval '11 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('fe8831af-5336-58c2-99d9-63c3c8b4a87b', u, 'movie', 64690, 'Few words, maximum mood.', now() - interval '11 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', 'fe8831af-5336-58c2-99d9-63c3c8b4a87b', '', '{"review": {"reviewID": "FE8831AF-5336-58C2-99D9-63C3C8B4A87B", "movieID": 64690, "title": "Drive", "year": "2011", "posterPath": "/602vevIURmpDfzbnv5Ubi6wIkQm.jpg", "rating": 8, "text": "Few words, maximum mood."}}'::jsonb, now() - interval '11 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 493922, 9, now() - interval '14 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('d1fe225d-31dd-5982-9676-cd31afd20541', u, 'movie', 493922, 'I slept with the lights on.', now() - interval '14 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', 'd1fe225d-31dd-5982-9676-cd31afd20541', '', '{"review": {"reviewID": "D1FE225D-31DD-5982-9676-CD31AFD20541", "movieID": 493922, "title": "Hereditary", "year": "2018", "posterPath": "/4GFPuL14eXi66V96xBWY73Y9PfR.jpg", "rating": 9, "text": "I slept with the lights on."}}'::jsonb, now() - interval '14 hours') on conflict do nothing;

  -- max_test008
  u := '5f972a84-8a35-5a2a-b075-92d6d5996fb0';
  if not exists (select 1 from auth.users where id = u) then
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new)
    values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', 'max.test008@example.com',
      extensions.crypt(test_password, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{"username":"max_test008"}', now(), now(), '', '', '', '');
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', 'max.test008@example.com'), 'email', now(), now(), now());
  end if;
  update public.profiles set display_name = 'Max test.008', bio = 'Test account. Movie nights and long arguments.', banner_media_type = 'movie', banner_tmdb_id = 157336, banner_backdrop = '/8sNiAPPYU14PUepFNeSNGUTiHW.jpg', banner_poster = '/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg', banner_title = 'Interstellar' where id = u;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 157336, 0) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 680, 1) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 807, 2) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 27205, 3) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 238, 4) on conflict do nothing;
  insert into public.favorite_actors (user_id, person_id, position) values (u, 6193, 0) on conflict do nothing;
  insert into public.favorite_actors (user_id, person_id, position) values (u, 2524, 1) on conflict do nothing;
  insert into public.favorite_directors (user_id, person_id, position) values (u, 525, 0) on conflict do nothing;
  insert into public.favorite_directors (user_id, person_id, position) values (u, 1032, 1) on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('ad0e9cce-5d34-5c3c-9c84-fe3ca1577b4c', u, 'Nolan marathon', 'Clear your whole Sunday.', true, 'ocean', now() - interval '17 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('d91e42a9-75b5-518b-8f08-2ddd5d88182a', 'ad0e9cce-5d34-5c3c-9c84-fe3ca1577b4c', 'movie', 157336, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('c3668482-874f-5950-a535-b05978803b11', 'ad0e9cce-5d34-5c3c-9c84-fe3ca1577b4c', 'movie', 27205, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('66ec0382-c0d4-561a-9995-074b1c073d4e', 'ad0e9cce-5d34-5c3c-9c84-fe3ca1577b4c', 'movie', 155, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('ab3cc845-2c4b-57c9-a2ea-34f68df02001', 'ad0e9cce-5d34-5c3c-9c84-fe3ca1577b4c', 'movie', 872585, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', 'ad0e9cce-5d34-5c3c-9c84-fe3ca1577b4c', 'Order matters. Argue with me.', '{"collection": {"collectionID": "AD0E9CCE-5D34-5C3C-9C84-FE3CA1577B4C", "title": "Nolan marathon", "details": "Clear your whole Sunday.", "themeID": "ocean", "posterPaths": ["/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg", "/ljsZTbVsrQSqZgWeep2B1QiDKuh.jpg", "/qJ2tW6WMUDux911r6m7haRef0WH.jpg", "/8Gxv8gSFCU0XGDykEGv7zR1n2ua.jpg"], "filmCount": 4}}'::jsonb, now() - interval '17 hours') on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('fbf16805-1ad8-50ff-ba7e-0118718f3678', u, 'Crime classics', 'Slow burn, sharp dialogue.', true, 'forest', now() - interval '20 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('3b438576-4f72-5e16-859a-9d4dbbbe22da', 'fbf16805-1ad8-50ff-ba7e-0118718f3678', 'movie', 238, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('1074f350-e995-571e-b17c-18fcb0472d87', 'fbf16805-1ad8-50ff-ba7e-0118718f3678', 'movie', 680, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('6b90d4b3-ba35-5780-bf2b-13c90d4691fb', 'fbf16805-1ad8-50ff-ba7e-0118718f3678', 'movie', 769, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('6cf76871-989d-5c8a-99c5-2cea8aed08dc', 'fbf16805-1ad8-50ff-ba7e-0118718f3678', 'movie', 807, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', 'fbf16805-1ad8-50ff-ba7e-0118718f3678', 'Which one is the best?', '{"collection": {"collectionID": "FBF16805-1AD8-50FF-BA7E-0118718F3678", "title": "Crime classics", "details": "Slow burn, sharp dialogue.", "themeID": "forest", "posterPaths": ["/3bhkrj58Vtu7enYsRolD1fZdja1.jpg", "/vQWk5YBFWF4bZaofAbv0tShwBvQ.jpg", "/9OkCLM73MIU2CrKZbqiT8Ln1wY2.jpg", "/191nKfP0ehp3uIvWqgPbFmI4lv9.jpg"], "filmCount": 4}}'::jsonb, now() - interval '20 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 157336, 10, now() - interval '23 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('424610a1-4241-54d8-bf7d-afeacdf564d7', u, 'movie', 157336, 'The docking scene. Nothing else to add.', now() - interval '23 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '424610a1-4241-54d8-bf7d-afeacdf564d7', '', '{"review": {"reviewID": "424610A1-4241-54D8-BF7D-AFEACDF564D7", "movieID": 157336, "title": "Interstellar", "year": "2014", "posterPath": "/yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg", "rating": 10, "text": "The docking scene. Nothing else to add."}}'::jsonb, now() - interval '23 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 680, 9, now() - interval '26 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('c2f04b34-c27f-5886-8896-dda348325a79', u, 'movie', 680, 'Still cooler than everything.', now() - interval '26 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', 'c2f04b34-c27f-5886-8896-dda348325a79', '', '{"review": {"reviewID": "C2F04B34-C27F-5886-8896-DDA348325A79", "movieID": 680, "title": "Pulp Fiction", "year": "1994", "posterPath": "/vQWk5YBFWF4bZaofAbv0tShwBvQ.jpg", "rating": 9, "text": "Still cooler than everything."}}'::jsonb, now() - interval '26 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 807, 8, now() - interval '29 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '195e7054-c627-5040-9e22-62c865156d4b', '', '{"review": {"reviewID": "195E7054-C627-5040-9E22-62C865156D4B", "movieID": 807, "title": "Se7en", "year": "1995", "posterPath": "/191nKfP0ehp3uIvWqgPbFmI4lv9.jpg", "rating": 8, "text": ""}}'::jsonb, now() - interval '29 hours') on conflict do nothing;

  -- lena_test008
  u := 'f86ee393-c528-521d-abaf-a2f8e987c4c0';
  if not exists (select 1 from auth.users where id = u) then
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new)
    values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', 'lena.test008@example.com',
      extensions.crypt(test_password, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{"username":"lena_test008"}', now(), now(), '', '', '', '');
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', 'lena.test008@example.com'), 'email', now(), now(), now());
  end if;
  update public.profiles set display_name = 'Lena test.008', bio = 'Test account. Animation and color.', banner_media_type = 'movie', banner_tmdb_id = 129, banner_backdrop = '/mSDsSDwaP3E7dEfUPWy4J0djt4O.jpg', banner_poster = '/jUo8cNmU400WtZiJss45HNXlQ2e.jpg', banner_title = 'Spirited Away' where id = u;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 129, 0) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 313369, 1) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 354912, 2) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 4935, 3) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 194, 4) on conflict do nothing;
  insert into public.favorite_actors (user_id, person_id, position) values (u, 1245, 0) on conflict do nothing;
  insert into public.favorite_directors (user_id, person_id, position) values (u, 138, 0) on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('00081025-c35e-5ed0-9977-e908bc222032', u, 'Hand-drawn worlds', 'Animation adults rewatch.', true, 'ocean', now() - interval '32 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('dd03b442-088b-5bf0-af14-c641820c51cf', '00081025-c35e-5ed0-9977-e908bc222032', 'movie', 129, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('83ec81f7-ad6c-594e-9eb5-b89e26b9be87', '00081025-c35e-5ed0-9977-e908bc222032', 'movie', 4935, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('f2f22f5e-c337-5c2d-bf48-3767600515f5', '00081025-c35e-5ed0-9977-e908bc222032', 'movie', 354912, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('30a7fc3a-4340-578d-93be-7e98e691e392', '00081025-c35e-5ed0-9977-e908bc222032', 'movie', 150540, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', '00081025-c35e-5ed0-9977-e908bc222032', 'My comfort shelf.', '{"collection": {"collectionID": "00081025-C35E-5ED0-9977-E908BC222032", "title": "Hand-drawn worlds", "details": "Animation adults rewatch.", "themeID": "ocean", "posterPaths": ["/jUo8cNmU400WtZiJss45HNXlQ2e.jpg", "/13kOl2v0nD2OLbVSHnHk8GUFEhO.jpg", "/6Ryitt95xrO8KXuqRGm1fUuNwqF.jpg", "/2H1TmgdfNtsKlU9jKdeNyYL5y8T.jpg"], "filmCount": 4}}'::jsonb, now() - interval '32 hours') on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('33798d9f-2758-50f8-9c5c-d0bc493bd646', u, 'Love stories', 'Romance without sugar overload.', true, 'plum', now() - interval '35 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('6cd71e00-9563-5a10-818f-6d02ae31af2d', '33798d9f-2758-50f8-9c5c-d0bc493bd646', 'movie', 313369, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('20b44a97-cc02-5ac3-82e4-34807c0f3700', '33798d9f-2758-50f8-9c5c-d0bc493bd646', 'movie', 194, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('def5b3bc-8f46-5321-ac40-c25489c8060a', '33798d9f-2758-50f8-9c5c-d0bc493bd646', 'movie', 38, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('780800b4-f5d9-5303-973f-7c286c897729', '33798d9f-2758-50f8-9c5c-d0bc493bd646', 'movie', 122906, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', '33798d9f-2758-50f8-9c5c-d0bc493bd646', 'Pick one for the weekend.', '{"collection": {"collectionID": "33798D9F-2758-50F8-9C5C-D0BC493BD646", "title": "Love stories", "details": "Romance without sugar overload.", "themeID": "plum", "posterPaths": ["/uDO8zWDhfWwoFdKS4fzkUJt0Rf0.jpg", "/nSxDa3M9aMvGVLoItzWTepQ5h5d.jpg", "/5MwkWH9tYHv3mV9OdYTMR5qreIz.jpg", "/ls6zswrOZVhCXQBh96DlbnLBajM.jpg"], "filmCount": 4}}'::jsonb, now() - interval '35 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 129, 10, now() - interval '38 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('3ccdf224-b348-559d-a7f4-98d9e5d3357c', u, 'movie', 129, 'Every rewatch finds a new corner.', now() - interval '38 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '3ccdf224-b348-559d-a7f4-98d9e5d3357c', '', '{"review": {"reviewID": "3CCDF224-B348-559D-A7F4-98D9E5D3357C", "movieID": 129, "title": "Spirited Away", "year": "2001", "posterPath": "/jUo8cNmU400WtZiJss45HNXlQ2e.jpg", "rating": 10, "text": "Every rewatch finds a new corner."}}'::jsonb, now() - interval '38 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 313369, 8, now() - interval '41 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('0d0b41cb-b8f5-536e-9c35-361a5349fe91', u, 'movie', 313369, 'The ending still hurts.', now() - interval '41 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '0d0b41cb-b8f5-536e-9c35-361a5349fe91', '', '{"review": {"reviewID": "0D0B41CB-B8F5-536E-9C35-361A5349FE91", "movieID": 313369, "title": "La La Land", "year": "2016", "posterPath": "/uDO8zWDhfWwoFdKS4fzkUJt0Rf0.jpg", "rating": 8, "text": "The ending still hurts."}}'::jsonb, now() - interval '41 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 354912, 9, now() - interval '44 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('5e0628dd-170d-52a3-b966-256ebd45ce0c', u, 'movie', 354912, 'Bring tissues.', now() - interval '44 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '5e0628dd-170d-52a3-b966-256ebd45ce0c', '', '{"review": {"reviewID": "5E0628DD-170D-52A3-B966-256EBD45CE0C", "movieID": 354912, "title": "Coco", "year": "2017", "posterPath": "/6Ryitt95xrO8KXuqRGm1fUuNwqF.jpg", "rating": 9, "text": "Bring tissues."}}'::jsonb, now() - interval '44 hours') on conflict do nothing;

  -- oleg_test008
  u := '6f5182de-b4be-5bab-891e-2902391dab0c';
  if not exists (select 1 from auth.users where id = u) then
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new)
    values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', 'oleg.test008@example.com',
      extensions.crypt(test_password, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{"username":"oleg_test008"}', now(), now(), '', '', '', '');
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', 'oleg.test008@example.com'), 'email', now(), now(), now());
  end if;
  update public.profiles set display_name = 'Oleg test.008', bio = 'Test account. Loud sound, big screen.', banner_media_type = 'movie', banner_tmdb_id = 76341, banner_backdrop = '/uT895WNwm0aIJRtGizcQhrejWUo.jpg', banner_poster = '/ulcAi4dKpAjHwYGS08vNyx9H6I9.jpg', banner_title = 'Mad Max: Fury Road' where id = u;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 76341, 0) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 530915, 1) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 603, 2) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 245891, 3) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 857, 4) on conflict do nothing;
  insert into public.favorite_actors (user_id, person_id, position) values (u, 2524, 0) on conflict do nothing;
  insert into public.favorite_actors (user_id, person_id, position) values (u, 6193, 1) on conflict do nothing;
  insert into public.favorite_directors (user_id, person_id, position) values (u, 1032, 0) on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('e05aa0f6-d0dd-5859-89be-1224bf55a070', u, 'Pure adrenaline', 'Action that never lets go.', true, 'ember', now() - interval '47 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('b431b811-86b3-5236-a090-a15b44bc1d60', 'e05aa0f6-d0dd-5859-89be-1224bf55a070', 'movie', 76341, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('ab8d9217-5704-5e85-9978-b7416941610a', 'e05aa0f6-d0dd-5859-89be-1224bf55a070', 'movie', 245891, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('a02625ae-8fa4-5ede-9ec3-8113eef93a31', 'e05aa0f6-d0dd-5859-89be-1224bf55a070', 'movie', 562, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('9440f4a4-7c9a-552c-b4c0-214ab553530c', 'e05aa0f6-d0dd-5859-89be-1224bf55a070', 'movie', 603, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', 'e05aa0f6-d0dd-5859-89be-1224bf55a070', 'Turn the volume up.', '{"collection": {"collectionID": "E05AA0F6-D0DD-5859-89BE-1224BF55A070", "title": "Pure adrenaline", "details": "Action that never lets go.", "themeID": "ember", "posterPaths": ["/ulcAi4dKpAjHwYGS08vNyx9H6I9.jpg", "/wXqWR7dHncNRbxoEGybEy7QTe9h.jpg", "/7Bjd8kfmDSOzpmhySpEhkUyK2oH.jpg", "/dXNAPwY7VrqMAo51EKhhCJfaGb5.jpg"], "filmCount": 4}}'::jsonb, now() - interval '47 hours') on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('40b9d1c4-4d31-5958-9b33-b16b20db6140', u, 'War on screen', 'Hard to watch, harder to forget.', true, 'forest', now() - interval '50 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('ccda8653-b797-58a1-ab6f-3a5c827a9a56', '40b9d1c4-4d31-5958-9b33-b16b20db6140', 'movie', 857, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('954a4b63-5058-5061-9838-439e7f75b601', '40b9d1c4-4d31-5958-9b33-b16b20db6140', 'movie', 530915, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('ccdf771f-1aee-5bde-b5a4-3c93eb54ed8d', '40b9d1c4-4d31-5958-9b33-b16b20db6140', 'movie', 374720, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('ab2f35da-e44e-5570-b970-791da234dfe0', '40b9d1c4-4d31-5958-9b33-b16b20db6140', 'movie', 424, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', '40b9d1c4-4d31-5958-9b33-b16b20db6140', '', '{"collection": {"collectionID": "40B9D1C4-4D31-5958-9B33-B16B20DB6140", "title": "War on screen", "details": "Hard to watch, harder to forget.", "themeID": "forest", "posterPaths": ["/uqx37cS8cpHg8U35f9U5IBlrCV3.jpg", "/iZf0KyrE25z1sage4SYFLCCrMi9.jpg", "/b4Oe15CGLL61Ped0RAS9JpqdmCt.jpg", "/sF1U4EUQS8YHUYjNl3pMGNIQyr0.jpg"], "filmCount": 4}}'::jsonb, now() - interval '50 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 76341, 10, now() - interval '53 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('25fce69a-77c3-52cd-b4d5-49a2b26ab929', u, 'movie', 76341, 'Two hours of one perfect chase.', now() - interval '53 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '25fce69a-77c3-52cd-b4d5-49a2b26ab929', '', '{"review": {"reviewID": "25FCE69A-77C3-52CD-B4D5-49A2B26AB929", "movieID": 76341, "title": "Mad Max: Fury Road", "year": "2015", "posterPath": "/ulcAi4dKpAjHwYGS08vNyx9H6I9.jpg", "rating": 10, "text": "Two hours of one perfect chase."}}'::jsonb, now() - interval '53 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 530915, 9, now() - interval '56 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('2a4df0df-a3df-5a8c-bfec-b390bfb07b78', u, 'movie', 530915, 'Felt like one breath.', now() - interval '56 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '2a4df0df-a3df-5a8c-bfec-b390bfb07b78', '', '{"review": {"reviewID": "2A4DF0DF-A3DF-5A8C-BFEC-B390BFB07B78", "movieID": 530915, "title": "1917", "year": "2019", "posterPath": "/iZf0KyrE25z1sage4SYFLCCrMi9.jpg", "rating": 9, "text": "Felt like one breath."}}'::jsonb, now() - interval '56 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 603, 9, now() - interval '59 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('c01f689b-1568-5b46-a785-8245b6228c6c', u, 'movie', 603, 'Aged better than its sequels.', now() - interval '59 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', 'c01f689b-1568-5b46-a785-8245b6228c6c', '', '{"review": {"reviewID": "C01F689B-1568-5B46-A785-8245B6228C6C", "movieID": 603, "title": "The Matrix", "year": "1999", "posterPath": "/dXNAPwY7VrqMAo51EKhhCJfaGb5.jpg", "rating": 9, "text": "Aged better than its sequels."}}'::jsonb, now() - interval '59 hours') on conflict do nothing;

  -- nora_test008
  u := 'ce0c78a5-532b-50c2-91c3-ae73fae7c6e6';
  if not exists (select 1 from auth.users where id = u) then
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new)
    values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', 'nora.test008@example.com',
      extensions.crypt(test_password, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{"username":"nora_test008"}', now(), now(), '', '', '', '');
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', 'nora.test008@example.com'), 'email', now(), now(), now());
  end if;
  update public.profiles set display_name = 'Nora test.008', bio = 'Test account. One more episode.', banner_media_type = 'tv', banner_tmdb_id = 1396, banner_backdrop = '/tsRy63Mu5cu8etL1X7ZLyf7UP1M.jpg', banner_poster = '/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg', banner_title = 'Breaking Bad' where id = u;
  insert into public.favorite_series (user_id, tmdb_id, position) values (u, 95396, 0) on conflict do nothing;
  insert into public.favorite_series (user_id, tmdb_id, position) values (u, 1396, 1) on conflict do nothing;
  insert into public.favorite_series (user_id, tmdb_id, position) values (u, 2316, 2) on conflict do nothing;
  insert into public.favorite_series (user_id, tmdb_id, position) values (u, 87108, 3) on conflict do nothing;
  insert into public.favorite_series (user_id, tmdb_id, position) values (u, 8592, 4) on conflict do nothing;
  insert into public.favorite_actors (user_id, person_id, position) values (u, 17419, 0) on conflict do nothing;
  insert into public.favorite_directors (user_id, person_id, position) values (u, 7467, 0) on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('861b7d02-8e80-5704-9773-effd950dbb28', u, 'Binge in one weekend', 'Short, dense, unforgettable.', true, 'plum', now() - interval '62 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('50af5ec4-a8a7-58b5-b9d5-832f8521f0e1', '861b7d02-8e80-5704-9773-effd950dbb28', 'tv', 87108, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('540c3e4c-0b4f-54f4-86f0-b6e225f58abb', '861b7d02-8e80-5704-9773-effd950dbb28', 'tv', 95396, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('a8520eb5-01ba-5313-8f73-4edb9410a1fa', '861b7d02-8e80-5704-9773-effd950dbb28', 'tv', 1396, 2) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', '861b7d02-8e80-5704-9773-effd950dbb28', 'Cancel your plans.', '{"collection": {"collectionID": "861B7D02-8E80-5704-9773-EFFD950DBB28", "title": "Binge in one weekend", "details": "Short, dense, unforgettable.", "themeID": "plum", "posterPaths": ["/hlLXt2tOPT6RRnjiUmoxyG1LTFi.jpg", "/pPHpeI2X1qEd1CS1SeyrdhZ4qnT.jpg", "/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg"], "filmCount": 3}}'::jsonb, now() - interval '62 hours') on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('6e9f00c6-9921-5ed4-9df0-cf0d70819fe6', u, 'Comfort comedies', 'For tired evenings.', true, 'ocean', now() - interval '65 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('c9fa44cf-00e1-58c5-9a34-e07e2a3c31dd', '6e9f00c6-9921-5ed4-9df0-cf0d70819fe6', 'tv', 2316, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('64eb1af1-58c1-52dd-b295-a0f95e577a19', '6e9f00c6-9921-5ed4-9df0-cf0d70819fe6', 'tv', 8592, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('61b0c882-2460-5be5-bd27-329b7e12a85d', '6e9f00c6-9921-5ed4-9df0-cf0d70819fe6', 'tv', 1668, 2) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', '6e9f00c6-9921-5ed4-9df0-cf0d70819fe6', 'What do you rewatch?', '{"collection": {"collectionID": "6E9F00C6-9921-5ED4-9DF0-CF0D70819FE6", "title": "Comfort comedies", "details": "For tired evenings.", "themeID": "ocean", "posterPaths": ["/dg9e5fPRRId8PoBE0F6jl5y85Eu.jpg", "/5IOj62y2Eb2ngyYmEn1IJ7bFhzH.jpg", "/2koX1xLkpTQM4IZebYvKysFW1Nh.jpg"], "filmCount": 3}}'::jsonb, now() - interval '65 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'tv', 95396, 9, now() - interval '68 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('bbc9df84-26d5-50ae-80d2-cf88ccff90bf', u, 'tv', 95396, 'The most stressful office on television.', now() - interval '68 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', 'bbc9df84-26d5-50ae-80d2-cf88ccff90bf', '', '{"review": {"reviewID": "BBC9DF84-26D5-50AE-80D2-CF88CCFF90BF", "movieID": -95396, "title": "Severance", "year": "2022", "posterPath": "/pPHpeI2X1qEd1CS1SeyrdhZ4qnT.jpg", "rating": 9, "text": "The most stressful office on television."}}'::jsonb, now() - interval '68 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'tv', 1396, 10, now() - interval '71 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('25a34999-dc4f-597e-95bc-047b2528d13d', u, 'tv', 1396, 'The standard for everything else.', now() - interval '71 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '25a34999-dc4f-597e-95bc-047b2528d13d', '', '{"review": {"reviewID": "25A34999-DC4F-597E-95BC-047B2528D13D", "movieID": -1396, "title": "Breaking Bad", "year": "2008", "posterPath": "/anFx9aTOOYqgS3v7x3R84Kz67ly.jpg", "rating": 10, "text": "The standard for everything else."}}'::jsonb, now() - interval '71 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'tv', 2316, 8, now() - interval '74 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('2f31cf0a-bf45-5f33-864c-eb6bc9280333', u, 'tv', 2316, 'Warm like a blanket.', now() - interval '74 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '2f31cf0a-bf45-5f33-864c-eb6bc9280333', '', '{"review": {"reviewID": "2F31CF0A-BF45-5F33-864C-EB6BC9280333", "movieID": -2316, "title": "The Office", "year": "2005", "posterPath": "/dg9e5fPRRId8PoBE0F6jl5y85Eu.jpg", "rating": 8, "text": "Warm like a blanket."}}'::jsonb, now() - interval '74 hours') on conflict do nothing;

  -- artem_test008
  u := '106c332c-6aee-5cf2-93a7-eebb69205962';
  if not exists (select 1 from auth.users where id = u) then
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new)
    values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated', 'artem.test008@example.com',
      extensions.crypt(test_password, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{"username":"artem_test008"}', now(), now(), '', '', '', '');
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), u, u::text, jsonb_build_object('sub', u::text, 'email', 'artem.test008@example.com'), 'email', now(), now(), now());
  end if;
  update public.profiles set display_name = 'Artem test.008', bio = 'Test account. Comedy, fantasy and midnight picks.', banner_media_type = 'movie', banner_tmdb_id = 120, banner_backdrop = '/oiwc338EoBgS4sEI2ixAny4KQKg.jpg', banner_poster = '/6oom5QYQ2yQTMJIbnvbkBL9cHo6.jpg', banner_title = 'The Lord of the Rings: The Fellowship of the Ring' where id = u;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 120, 0) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 105, 1) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 120467, 2) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 121, 3) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 8363, 4) on conflict do nothing;
  insert into public.favorite_movies (user_id, tmdb_id, position) values (u, 18785, 5) on conflict do nothing;
  insert into public.favorite_actors (user_id, person_id, position) values (u, 6193, 0) on conflict do nothing;
  insert into public.favorite_directors (user_id, person_id, position) values (u, 525, 0) on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('fca33840-6972-53d8-93a0-9ba0359ab209', u, 'Fantasy journeys', 'Maps, swords and long roads.', true, 'forest', now() - interval '77 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('46985bd1-0e00-5120-a2f7-25303d042c55', 'fca33840-6972-53d8-93a0-9ba0359ab209', 'movie', 120, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('e5a7909c-6b99-58df-a7fa-a191cbd3c8de', 'fca33840-6972-53d8-93a0-9ba0359ab209', 'movie', 121, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('a73fdcb0-70d4-51f6-8cb0-ef509a48cdae', 'fca33840-6972-53d8-93a0-9ba0359ab209', 'movie', 122, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('c8c8068c-a2b0-5fbb-8bf8-4c2894a7d46c', 'fca33840-6972-53d8-93a0-9ba0359ab209', 'movie', 671, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', 'fca33840-6972-53d8-93a0-9ba0359ab209', 'Extended editions only.', '{"collection": {"collectionID": "FCA33840-6972-53D8-93A0-9BA0359AB209", "title": "Fantasy journeys", "details": "Maps, swords and long roads.", "themeID": "forest", "posterPaths": ["/6oom5QYQ2yQTMJIbnvbkBL9cHo6.jpg", "/5VTN0pR8gcqV3EPUHHfMGnJYN9L.jpg", "/rCzpDGLbOoPwLjy3OAm5NUPOTrC.jpg", "/wuMc08IPKEatf9rnMNXvIDxqP4W.jpg"], "filmCount": 4}}'::jsonb, now() - interval '77 hours') on conflict do nothing;
  insert into public.collections (id, owner_id, title, details, is_public, theme_id, created_at) values ('6279a144-59ef-555d-9c81-7b87327e7ff7', u, 'Laugh out loud', 'Comedies that still work.', true, 'ember', now() - interval '80 hours') on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('cdb3c87c-1731-5326-b195-c5e9bdaa9e4a', '6279a144-59ef-555d-9c81-7b87327e7ff7', 'movie', 8363, 0) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('9189cd72-208a-5c62-899a-90ecf01cd832', '6279a144-59ef-555d-9c81-7b87327e7ff7', 'movie', 18785, 1) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('091d55c4-8c71-57b4-bf6a-a96e91d6357b', '6279a144-59ef-555d-9c81-7b87327e7ff7', 'movie', 120467, 2) on conflict do nothing;
  insert into public.collection_items (id, collection_id, media_type, tmdb_id, position) values ('9e3b63ee-2c12-5eb1-827a-bf7762d1e8dc', '6279a144-59ef-555d-9c81-7b87327e7ff7', 'movie', 105, 3) on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'collection', '6279a144-59ef-555d-9c81-7b87327e7ff7', '', '{"collection": {"collectionID": "6279A144-59EF-555D-9C81-7B87327E7FF7", "title": "Laugh out loud", "details": "Comedies that still work.", "themeID": "ember", "posterPaths": ["/ek8e8txUyUwd2BNqj6lFEerJfbq.jpg", "/A0uS9rHR56FeBtpjVki16M5xxSW.jpg", "/eWdyYQreja6JGCzqHWXpWHDrrPo.jpg", "/vN5B5WgYscRGcQpVhHl6p9DDTP0.jpg"], "filmCount": 4}}'::jsonb, now() - interval '80 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 120, 10, now() - interval '83 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('de1b5201-42cc-52be-aa7a-89c4f1344893', u, 'movie', 120, 'I come back every December.', now() - interval '83 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', 'de1b5201-42cc-52be-aa7a-89c4f1344893', '', '{"review": {"reviewID": "DE1B5201-42CC-52BE-AA7A-89C4F1344893", "movieID": 120, "title": "The Lord of the Rings: The Fellowship of the Ring", "year": "2001", "posterPath": "/6oom5QYQ2yQTMJIbnvbkBL9cHo6.jpg", "rating": 10, "text": "I come back every December."}}'::jsonb, now() - interval '83 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 105, 9, now() - interval '86 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('bceb6823-8aac-5e3c-99f5-87e48fd8c9c5', u, 'movie', 105, 'Perfectly built script.', now() - interval '86 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', 'bceb6823-8aac-5e3c-99f5-87e48fd8c9c5', '', '{"review": {"reviewID": "BCEB6823-8AAC-5E3C-99F5-87E48FD8C9C5", "movieID": 105, "title": "Back to the Future", "year": "1985", "posterPath": "/vN5B5WgYscRGcQpVhHl6p9DDTP0.jpg", "rating": 9, "text": "Perfectly built script."}}'::jsonb, now() - interval '86 hours') on conflict do nothing;
  insert into public.ratings (user_id, media_type, tmdb_id, rating, created_at) values (u, 'movie', 120467, 8, now() - interval '89 hours') on conflict do nothing;
  insert into public.reviews (id, author_id, media_type, tmdb_id, body, created_at) values ('896a5a58-b12f-5675-961f-842b88bd4950', u, 'movie', 120467, 'Symmetry as a love language.', now() - interval '89 hours') on conflict do nothing;
  insert into public.posts (author_id, kind, ref_id, caption, payload, created_at) values (u, 'review', '896a5a58-b12f-5675-961f-842b88bd4950', '', '{"review": {"reviewID": "896A5A58-B12F-5675-961F-842B88BD4950", "movieID": 120467, "title": "The Grand Budapest Hotel", "year": "2014", "posterPath": "/eWdyYQreja6JGCzqHWXpWHDrrPo.jpg", "rating": 8, "text": "Symmetry as a love language."}}'::jsonb, now() - interval '89 hours') on conflict do nothing;

  -- Подписки и лайки между тестовыми аккаунтами
  insert into public.follows (follower_id, followee_id) values ('b6a56d48-7626-5ef7-916c-617123a803fb', '5f972a84-8a35-5a2a-b075-92d6d5996fb0') on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('b6a56d48-7626-5ef7-916c-617123a803fb', 'f86ee393-c528-521d-abaf-a2f8e987c4c0') on conflict do nothing;
  insert into public.post_likes (user_id, post_id) select 'b6a56d48-7626-5ef7-916c-617123a803fb', id from public.posts where author_id = '5f972a84-8a35-5a2a-b075-92d6d5996fb0' order by created_at desc limit 2 on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('5f972a84-8a35-5a2a-b075-92d6d5996fb0', 'f86ee393-c528-521d-abaf-a2f8e987c4c0') on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('5f972a84-8a35-5a2a-b075-92d6d5996fb0', '6f5182de-b4be-5bab-891e-2902391dab0c') on conflict do nothing;
  insert into public.post_likes (user_id, post_id) select '5f972a84-8a35-5a2a-b075-92d6d5996fb0', id from public.posts where author_id = 'f86ee393-c528-521d-abaf-a2f8e987c4c0' order by created_at desc limit 2 on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('f86ee393-c528-521d-abaf-a2f8e987c4c0', '6f5182de-b4be-5bab-891e-2902391dab0c') on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('f86ee393-c528-521d-abaf-a2f8e987c4c0', 'ce0c78a5-532b-50c2-91c3-ae73fae7c6e6') on conflict do nothing;
  insert into public.post_likes (user_id, post_id) select 'f86ee393-c528-521d-abaf-a2f8e987c4c0', id from public.posts where author_id = '6f5182de-b4be-5bab-891e-2902391dab0c' order by created_at desc limit 2 on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('6f5182de-b4be-5bab-891e-2902391dab0c', 'ce0c78a5-532b-50c2-91c3-ae73fae7c6e6') on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('6f5182de-b4be-5bab-891e-2902391dab0c', '106c332c-6aee-5cf2-93a7-eebb69205962') on conflict do nothing;
  insert into public.post_likes (user_id, post_id) select '6f5182de-b4be-5bab-891e-2902391dab0c', id from public.posts where author_id = 'ce0c78a5-532b-50c2-91c3-ae73fae7c6e6' order by created_at desc limit 2 on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('ce0c78a5-532b-50c2-91c3-ae73fae7c6e6', '106c332c-6aee-5cf2-93a7-eebb69205962') on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('ce0c78a5-532b-50c2-91c3-ae73fae7c6e6', 'b6a56d48-7626-5ef7-916c-617123a803fb') on conflict do nothing;
  insert into public.post_likes (user_id, post_id) select 'ce0c78a5-532b-50c2-91c3-ae73fae7c6e6', id from public.posts where author_id = '106c332c-6aee-5cf2-93a7-eebb69205962' order by created_at desc limit 2 on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('106c332c-6aee-5cf2-93a7-eebb69205962', 'b6a56d48-7626-5ef7-916c-617123a803fb') on conflict do nothing;
  insert into public.follows (follower_id, followee_id) values ('106c332c-6aee-5cf2-93a7-eebb69205962', '5f972a84-8a35-5a2a-b075-92d6d5996fb0') on conflict do nothing;
  insert into public.post_likes (user_id, post_id) select '106c332c-6aee-5cf2-93a7-eebb69205962', id from public.posts where author_id = 'b6a56d48-7626-5ef7-916c-617123a803fb' order by created_at desc limit 2 on conflict do nothing;
end
$seed$;

-- Удалить все тестовые аккаунты вместе с их данными:
-- delete from auth.users where email like '%.test008@example.com';
