-- Liked songs and playlists: private to their owner, valid songs only, and capped.
\ir _stub.sql
\ir ../schema.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('a0000000-0000-0000-0000-00000000000a', 'a@example.com', '{"name":"A","username":"aaa","city":"Lahore"}'),
  ('b0000000-0000-0000-0000-00000000000b', 'b@example.com', '{"name":"B","username":"bbb","city":"Karachi"}');

\set song '{"name":"Baila","sub":"RIXX","src":"audius","sid":"0dm5kK6","art":"https://creatornode.audius.co/content/QmQhvHHQn6PDWkm4qyRn6L6gC6rvztVtR5fUrhzBuJqQWb/480x480.jpg"}'
\set apple '{"name":"Nights","sub":"Frank Ocean","itunes":1146195719,"preview":"https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview/x.m4a"}'

set role authenticated;
select t.as_user('a0000000-0000-0000-0000-00000000000a');

-- likes
select t.is('L1 like a full song', t.err(format($q$insert into public.liked_tracks (key, track) values ('audius:0dm5kK6', %L)$q$, :'song')), 'ok');
select t.is('L2 like an Apple preview by its id', t.err(format($q$insert into public.liked_tracks (key, track) values ('itunes:1146195719', %L)$q$, :'apple')), 'ok');
select t.is('L3 the same song twice', t.err(format($q$insert into public.liked_tracks (key, track) values ('audius:0dm5kK6', %L)$q$, :'song')), '23505');
select t.is('L4 a key that does not match the song', t.err(format($q$insert into public.liked_tracks (key, track) values ('audius:other', %L)$q$, :'song')), '23514');
select t.is('L5 a song with nothing to play', t.err($q$insert into public.liked_tracks (key, track) values ('x', '{"name":"Silent"}')$q$), '23514');
select t.is('L6 a cover from another site', t.err($q$insert into public.liked_tracks (key, track) values ('audius:abc', '{"name":"A","src":"audius","sid":"abc","art":"https://evil.example/x.jpg"}')$q$), '23514');
select t.is('L7 like as someone else', t.err(format($q$insert into public.liked_tracks (user_id, key, track) values ('b0000000-0000-0000-0000-00000000000b', 'audius:0dm5kK6', %L)$q$, :'song')), '42501');
select t.is('L8 changing a like is not allowed', t.err($q$update public.liked_tracks set track = track$q$), '42501');

select t.as_user('b0000000-0000-0000-0000-00000000000b');
select t.is('L9 B sees none of A''s likes', (select count(*) from public.liked_tracks), 0::bigint);
delete from public.liked_tracks;
select t.as_user('a0000000-0000-0000-0000-00000000000a');
select t.is('L10 B could not delete A''s likes', (select count(*) from public.liked_tracks), 2::bigint);
select t.is('L11 unlike', t.err($q$delete from public.liked_tracks where key = 'itunes:1146195719'$q$), 'ok');
select t.is('L12 one like left', (select count(*) from public.liked_tracks), 1::bigint);

-- playlists
select t.is('P1 make a playlist', t.err($q$insert into public.playlists (name) values ('Late night')$q$), 'ok');
select id as pid from public.playlists where name = 'Late night' \gset
select t.is('P2 blank name', t.err($q$insert into public.playlists (name) values ('   ')$q$), '23514');
select t.is('P3 name over 60 characters', t.err($q$insert into public.playlists (name) values (repeat('x', 61))$q$), '23514');
select t.is('P4 a playlist for someone else', t.err($q$insert into public.playlists (owner, name) values ('b0000000-0000-0000-0000-00000000000b', 'Gift')$q$), '42501');
select t.is('P5 add a song', t.err(format($q$insert into public.playlist_tracks (playlist_id, key, track) values (%L, 'audius:0dm5kK6', %L)$q$, :'pid', :'song')), 'ok');
select t.is('P6 add it again', t.err(format($q$insert into public.playlist_tracks (playlist_id, key, track) values (%L, 'audius:0dm5kK6', %L)$q$, :'pid', :'song')), '23505');
select t.is('P7 rename', t.err(format($q$update public.playlists set name = 'Late night drives' where id = %L$q$, :'pid')), 'ok');
select t.is('P8 hand the playlist to someone else', t.err(format($q$update public.playlists set owner = 'b0000000-0000-0000-0000-00000000000b' where id = %L$q$, :'pid')), '42501');

select t.as_user('b0000000-0000-0000-0000-00000000000b');
select t.is('P9 B sees none of A''s playlists', (select count(*) from public.playlists), 0::bigint);
select t.is('P10 B sees none of A''s playlist songs', (select count(*) from public.playlist_tracks), 0::bigint);
select t.is('P11 B adds to A''s playlist', t.err(format($q$insert into public.playlist_tracks (playlist_id, key, track) values (%L, 'itunes:1146195719', %L)$q$, :'pid', :'apple')), '42501');
update public.playlists set name = 'Hacked' where id = :'pid';
delete from public.playlist_tracks where playlist_id = :'pid';
delete from public.playlists where id = :'pid';
select t.as_user('a0000000-0000-0000-0000-00000000000a');
select t.is('P12 B could not rename, empty or delete it', (select name || ':' || (select count(*) from public.playlist_tracks) from public.playlists where id = :'pid'), 'Late night drives:1');

-- limits
reset role;
insert into public.liked_tracks (user_id, key, track)
  select 'a0000000-0000-0000-0000-00000000000a', 'audius:n' || g, jsonb_build_object('name', 'n' || g, 'src', 'audius', 'sid', 'n' || g)
  from generate_series(1, 1999) g;
insert into public.playlists (owner, name) select 'a0000000-0000-0000-0000-00000000000a', 'p' || g from generate_series(1, 49) g;
insert into public.playlist_tracks (playlist_id, key, track)
  select :'pid', 'audius:m' || g, jsonb_build_object('name', 'm' || g, 'src', 'audius', 'sid', 'm' || g)
  from generate_series(1, 499) g;
set role authenticated;
select t.is('C1 the 2,001st like', t.err(format($q$insert into public.liked_tracks (key, track) values ('itunes:1146195719', %L)$q$, :'apple')), '42501');
select t.is('C2 the 51st playlist', t.err($q$insert into public.playlists (name) values ('One too many')$q$), '42501');
select t.is('C3 the 501st song in a playlist', t.err(format($q$insert into public.playlist_tracks (playlist_id, key, track) values (%L, 'itunes:1146195719', %L)$q$, :'pid', :'apple')), '42501');

-- signed out
set role anon;
select t.as_user(null);
select t.is('A1 signed out cannot read likes', t.err($q$select * from public.liked_tracks$q$), '42501');
select t.is('A2 signed out cannot read playlists', t.err($q$select * from public.playlist_tracks$q$), '42501');
select t.is('A3 signed out cannot call the ownership check', t.err($q$select public.owns_playlist(gen_random_uuid())$q$), '42501');

-- deleting the account takes the library with it
reset role;
delete from auth.users where id = 'a0000000-0000-0000-0000-00000000000a';
select t.is('D1 likes gone with the account', (select count(*) from public.liked_tracks), 0::bigint);
select t.is('D2 playlists and their songs gone with the account', (select count(*) from public.playlists) + (select count(*) from public.playlist_tracks), 0::bigint);
