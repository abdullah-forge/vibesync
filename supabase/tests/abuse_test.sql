-- Abuse shapes the audit found: many rows in one request, quotas on reports, pictures and
-- search, and oversized library rows. Everything runs as a signed-in person, never as the owner.
\ir _stub.sql
\ir ../schema.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('ab000000-0000-0000-0000-000000000001', 'a@example.com', '{"name":"Ann","username":"ann","city":"Lahore"}'),
  ('ab000000-0000-0000-0000-000000000002', 'b@example.com', '{"name":"Bob","username":"bob","city":"Lahore"}');

set role authenticated;
select t.as_user('ab000000-0000-0000-0000-000000000001');

-- one request with many rows
select t.is('AB1 2,001 likes in one request are refused',
  t.err($q$insert into public.liked_tracks (key, track) select 'audius:t' || g, jsonb_build_object('name', 'S', 'src', 'audius', 'sid', 't' || g) from generate_series(1, 2001) g$q$), '42501');
select t.is('AB2 and none of them stay', (select count(*) from public.liked_tracks), 0::bigint);
select t.is('AB3 2,000 likes in one request are fine',
  t.err($q$insert into public.liked_tracks (key, track) select 'audius:t' || g, jsonb_build_object('name', 'S', 'src', 'audius', 'sid', 't' || g) from generate_series(1, 2000) g$q$), 'ok');
select t.is('AB4 the 2,001st like is refused',
  t.err($q$insert into public.liked_tracks (key, track) values ('audius:t9999', '{"name":"S","src":"audius","sid":"t9999"}')$q$), '42501');
select t.is('AB5 51 playlists in one request are refused',
  t.err($q$insert into public.playlists (name) select 'P' || g from generate_series(1, 51) g$q$), '42501');
select t.is('AB6 50 are fine', t.err($q$insert into public.playlists (name) select 'P' || g from generate_series(1, 50) g$q$), 'ok');
select id as pl from public.playlists order by name limit 1 \gset
select t.is('AB7 501 songs into one playlist in one request are refused',
  t.err(format($q$insert into public.playlist_tracks (playlist_id, key, track) select %L, 'audius:t' || g, jsonb_build_object('name', 'S', 'src', 'audius', 'sid', 't' || g) from generate_series(1, 501) g$q$, :'pl')), '42501');
select t.is('AB8 2,001 songs spread over many playlists in one request are refused',
  t.err($q$insert into public.playlist_tracks (playlist_id, key, track) select p.id, 'audius:t' || g, jsonb_build_object('name', 'S', 'src', 'audius', 'sid', 't' || g) from (select id, row_number() over (order by name) n from public.playlists) p, generate_series(1, 100) g where p.n <= 21$q$), '42501');
select t.is('AB9 2,000 over several playlists are fine',
  t.err($q$insert into public.playlist_tracks (playlist_id, key, track) select p.id, 'audius:t' || g, jsonb_build_object('name', 'S', 'src', 'audius', 'sid', 't' || g) from (select id, row_number() over (order by name) n from public.playlists) p, generate_series(1, 400) g where p.n <= 5$q$), 'ok');
select t.is('AB10 but one more anywhere is refused',
  t.err(format($q$insert into public.playlist_tracks (playlist_id, key, track) select id, 'audius:x1', '{"name":"S","src":"audius","sid":"x1"}' from public.playlists where id <> %L order by name desc limit 1$q$, :'pl')), '42501');
select t.is('AB11 a library row over 1 KB is refused',
  t.err($q$insert into public.playlists (name) values ('x')$q$) || ' ' ||
  t.err($q$delete from public.liked_tracks where key = 'audius:t1'$q$) || ' ' ||
  t.err($q$insert into public.liked_tracks (key, track) values ('audius:big', jsonb_build_object('name', repeat('n', 80), 'sub', repeat('s', 80), 'src', 'audius', 'sid', 'big', 'art', 'https://is1-ssl.mzstatic.com/' || repeat('a', 360), 'preview', 'https://audio-ssl.itunes.apple.com/' || repeat('b', 360), 'mbid', '00000000-0000-0000-0000-000000000000', 'style', 1, 'pal', 1, 'seed', 1, 'itunes', 1))$q$),
  '42501 ok 23514');

-- reports
select t.as_user('ab000000-0000-0000-0000-000000000002');
select t.is('AB12 6 reports in one request are refused',
  t.err($q$insert into public.reports (target_kind, target_id, reason) select 'user', gen_random_uuid(), 'spam' from generate_series(1, 6)$q$), 'P0001');
select t.is('AB13 5 are fine', t.err($q$insert into public.reports (target_kind, target_id, reason) select 'user', gen_random_uuid(), 'spam' from generate_series(1, 5)$q$), 'ok');
reset role;
update public.action_log set at = now() - interval '2 minutes';
insert into public.action_log (who, kind, at) select 'ab000000-0000-0000-0000-000000000002', 'report', now() - interval '2 minutes' from generate_series(1, 15);
set role authenticated;
select t.as_user('ab000000-0000-0000-0000-000000000002');
select t.is('AB14 and not more than 20 a day', t.err($q$insert into public.reports (target_kind, target_id, reason) values ('user', gen_random_uuid(), 'spam')$q$), 'P0001');

-- profile pictures
select t.is('AB15 a first picture', t.err($q$update public.profiles set avatar = 'AAAA' where id = auth.uid()$q$), 'ok');
select t.is('AB16 a second one', t.err($q$update public.profiles set avatar = 'BBBB' where id = auth.uid()$q$), 'ok');
select t.is('AB17 a third in the same minute is refused', t.err($q$update public.profiles set avatar = 'CCCC' where id = auth.uid()$q$), 'P0001');
select t.is('AB18 saving the name with the same picture is fine', t.err($q$update public.profiles set name = 'Bobby', avatar = 'BBBB' where id = auth.uid()$q$), 'ok');

-- search
do $$ begin
  for i in 1..30 loop
    perform * from public.search_people('an');
  end loop;
end $$;
select t.is('AB19 the 31st search in a minute is refused', t.err($q$select * from public.search_people('an')$q$), 'P0001');
