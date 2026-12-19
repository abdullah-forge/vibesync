-- Battles and votes: who can start, vote on, change and delete a battle, which sides are
-- accepted, and that the server's clock wins over the app's.
\ir _stub.sql
\ir ../schema.sql
\ir ../seed.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('a4000000-0000-0000-0000-000000000001', 'ali@example.com', '{"name":"Ali","username":"ali","city":"Lahore"}'),
  ('b4000000-0000-0000-0000-000000000002', 'sara@example.com', '{"name":"Sara","username":"sara","city":"Lahore"}'),
  ('c4000000-0000-0000-0000-000000000003', 'cy@example.com', '{"name":"Cy","username":"cy_x","city":"Karachi"}');

select t.is('BT1 the six starter battles load with the side checks on', (select count(*) from public.battles), 6::bigint);
select id as bid from public.battles order by ends_at, id limit 1 \gset
select id as bid2 from public.battles order by ends_at, id offset 1 limit 1 \gset

set role authenticated;
select t.as_user('a4000000-0000-0000-0000-000000000001');

-- starting a battle
select t.is('BT2 start a battle', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '1 day')$q$), 'ok');
select t.is('BT3 start one with votes already on it', t.err($q$insert into public.battles (kind, a, b, votes_a, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', 5, now() + interval '1 day')$q$), '42501');
select t.is('BT4 start one that runs 10 days', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '10 days')$q$), '42501');
select t.is('BT5 start one in someone else''s name', t.err($q$insert into public.battles (kind, a, b, ends_at, created_by) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '1 day', 'b4000000-0000-0000-0000-000000000002')$q$), '42501');
insert into public.battles (kind, a, b, ends_at, created_at) values ('album', '{"name":"Dated"}', '{"name":"Y"}', now() + interval '1 day', '2000-01-01');
select t.is('BT6 a battle sent with a date in 2000 gets the server''s time', (select created_at > now() - interval '1 minute' from public.battles where a ->> 'name' = 'Dated'), true);
select id as dated from public.battles where a ->> 'name' = 'Dated' \gset

-- what a side may hold
select t.is('BT7 a side whose name is a number', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":1}', '{"name":"B"}', now() + interval '1 day')$q$), '23514');
select t.is('BT8 cover art from another site', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('song', '{"name":"A","art":"https://evil.example/x.jpg"}', '{"name":"B"}', now() + interval '1 day')$q$), '23514');
select t.is('BT9 a key the app does not know', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('song', '{"name":"A","tracker":"x"}', '{"name":"B"}', now() + interval '1 day')$q$), '23514');
select t.is('BT10 a side over 2 KB', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('song', jsonb_build_object('name', 'A', 'sub', repeat('x', 5000)), '{"name":"B"}', now() + interval '1 day')$q$), '23514');
select t.is('BT11 an Apple song with its cover and preview', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('song',
  '{"name":"Rangeen","sub":"Hasan Raheem","art":"https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/7e/dc/91/x/600x600bb.jpg","preview":"https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/54/x/mzaf_1.plus.aac.p.m4a","itunes":123}',
  '{"name":"Pasoori","sub":"Ali Sethi","style":1,"pal":2,"seed":3}', now() + interval '1 day')$q$), 'ok');
select t.is('BT12 a full song on Audius against one on Jamendo, with their covers', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('song',
  '{"name":"Desperation","sub":"Talha Anjum","art":"https://creatornode.audius.co/content/QmQhvHHQn6PDWkm4qyRn6L6gC6rvztVtR5fUrhzBuJqQWb/480x480.jpg","src":"audius","sid":"0dm5kK6"}',
  '{"name":"Some indie song","sub":"Someone","art":"https://usercontent.jamendo.com/?type=album&id=123&width=300","src":"jamendo","sid":"1532771"}',
  now() + interval '1 day')$q$), 'ok');
select t.is('BT13 a full song with no id', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('song', '{"name":"A","src":"audius"}', '{"name":"B"}', now() + interval '1 day')$q$), '23514');
select t.is('BT14 a music site we do not support', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('song', '{"name":"A","src":"spotify","sid":"abc"}', '{"name":"B"}', now() + interval '1 day')$q$), '23514');
select t.is('BT15 a song id with path characters', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('song', '{"name":"A","src":"audius","sid":"../../x"}', '{"name":"B"}', now() + interval '1 day')$q$), '23514');
select t.is('BT16 a cover from a look-alike Audius host', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('song', '{"name":"A","art":"https://evil.audius.co.example/content/Qm1/480x480.jpg"}', '{"name":"B"}', now() + interval '1 day')$q$), '23514');

-- voting
select t.is('BT17 vote', t.err(format($q$insert into public.votes (battle_id, side) values (%L, 0)$q$, :'bid')), 'ok');
select t.is('BT18 the vote shows on the battle''s counts', (select votes_a || '/' || votes_b from public.battles where id = :'bid'), '1/0');
select t.is('BT19 vote twice in one battle', t.err(format($q$insert into public.votes (battle_id, side) values (%L, 1)$q$, :'bid')), '23505');
select t.is('BT20 vote as someone else', t.err(format($q$insert into public.votes (battle_id, user_id, side) values (%L, 'b4000000-0000-0000-0000-000000000002', 1)$q$, :'bid')), '42501');
select t.is('BT21 a side other than 0 or 1', t.err(format($q$insert into public.votes (battle_id, side) values (%L, 2)$q$, :'bid2')), '23514');
insert into public.votes (battle_id, side, created_at) values (:'dated', 0, '2099-01-01');
select t.is('BT22 a vote sent with a date in 2099 gets the server''s time', (select created_at < now() + interval '1 minute' from public.votes where battle_id = :'dated'), true);

select t.as_user('b4000000-0000-0000-0000-000000000002');
insert into public.votes (battle_id, side) values (:'bid', 1);
select t.is('BT23 a second voter is counted too', (select votes_a || '/' || votes_b from public.battles where id = :'bid'), '1/1');
select t.is('BT24 you see only your own votes', (select count(*) from public.votes), 1::bigint);
update public.battles set votes_a = 999 where id = :'bid';
select t.is('BT25 nobody can edit the counts by hand', (select votes_a || '/' || votes_b from public.battles where id = :'bid'), '1/1');
delete from public.votes;
select t.is('BT26 a vote cannot be taken back', (select count(*) from public.votes), 1::bigint);
select t.is('BT27 the weekly top voters show names and counts', (select string_agg(name || ' ' || votes, ', ' order by name) from public.weekly_voters), 'Ali 2, Sara 1');

reset role;
insert into public.battles (id, kind, a, b, ends_at, created_by)
  values ('99999999-9999-9999-9999-999999999999', 'album', '{"name":"Old"}', '{"name":"Older"}', now() - interval '1 hour', null);
set role authenticated;
select t.is('BT28 vote in a battle that has ended', t.err($q$insert into public.votes (battle_id, side) values ('99999999-9999-9999-9999-999999999999', 0)$q$), '42501');

-- taking a battle back
insert into public.battles (kind, a, b, ends_at) values ('song', '{"name":"Mine"}', '{"name":"B"}', now() + interval '1 day');
insert into public.battles (kind, a, b, ends_at) values ('song', '{"name":"Older mine"}', '{"name":"B"}', now() + interval '1 day');
select id as mine from public.battles where a ->> 'name' = 'Mine' \gset
select id as older_mine from public.battles where a ->> 'name' = 'Older mine' \gset
select t.as_user('a4000000-0000-0000-0000-000000000001');
delete from public.battles where id = :'mine';
select t.is('BT29 nobody else can delete your battle', (select count(*) from public.battles where id = :'mine'), 1::bigint);
select t.as_user('b4000000-0000-0000-0000-000000000002');
delete from public.battles where id = :'mine';
select t.is('BT30 you can take back your own battle in its first hour', (select count(*) from public.battles where id = :'mine'), 0::bigint);
reset role;
update public.battles set created_at = now() - interval '2 hours' where id = :'older_mine';
set role authenticated;
delete from public.battles where id = :'older_mine';
select t.is('BT31 but not after that', (select count(*) from public.battles where id = :'older_mine'), 1::bigint);

-- at most ten new battles a day, even with the rate limit log cleared in between
select t.as_user('c4000000-0000-0000-0000-000000000003');
do $$ begin
  for i in 1..5 loop
    insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '1 day');
  end loop;
end $$;
reset role;
delete from public.action_log;
set role authenticated;
select t.as_user('c4000000-0000-0000-0000-000000000003');
do $$ begin
  for i in 1..5 loop
    insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '1 day');
  end loop;
end $$;
select t.is('BT32 ten battles in a day go through', (select count(*) from public.battles where created_by = auth.uid()), 10::bigint);
reset role;
delete from public.action_log;
set role authenticated;
select t.as_user('c4000000-0000-0000-0000-000000000003');
select t.is('BT33 the 11th that day is refused', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '1 day')$q$), '42501');

-- signed out
set role anon;
select t.as_user(null);
select t.is('BT34 signed out cannot read battles', t.err($q$select * from public.battles$q$), '42501');
select t.is('BT35 signed out cannot read votes', t.err($q$select * from public.votes$q$), '42501');
select t.is('BT36 signed out cannot vote', t.err(format($q$insert into public.votes (battle_id, side) values (%L, 0)$q$, :'bid')), '42501');
select t.is('BT37 signed out cannot read the weekly top voters', t.err($q$select * from public.weekly_voters$q$), '42501');
