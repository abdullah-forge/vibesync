-- Cities: city-only battles, the per-city split, city war, and how often you can move.
\ir _stub.sql
\ir ../schema.sql
\ir ../seed.sql

-- four Lahore users, two Karachi, one with a city not on the list, one with no city
insert into auth.users (id, email, raw_user_meta_data) values
  ('15000000-0000-0000-0000-000000000001', 'l1@example.com', '{"name":"L1","city":"Lahore"}'),
  ('15000000-0000-0000-0000-000000000002', 'l2@example.com', '{"name":"L2","city":"Lahore"}'),
  ('15000000-0000-0000-0000-000000000003', 'l3@example.com', '{"name":"L3","city":"Lahore"}'),
  ('15000000-0000-0000-0000-000000000004', 'l4@example.com', '{"name":"L4","city":"Lahore"}'),
  ('25000000-0000-0000-0000-000000000001', 'k1@example.com', '{"name":"K1","city":"Karachi"}'),
  ('25000000-0000-0000-0000-000000000002', 'k2@example.com', '{"name":"K2","city":"Karachi"}'),
  ('35000000-0000-0000-0000-000000000001', 'x1@example.com', '{"name":"X1","city":"Atlantis"}'),
  ('35000000-0000-0000-0000-000000000002', 'n1@example.com', '{"name":"N1"}');

select t.is('CT1 sign-up keeps a listed city and files anything else under Other',
  (select string_agg(name || ' ' || city, ', ' order by name) from public.profiles where name in ('L1', 'K1', 'X1', 'N1')),
  'K1 Karachi, L1 Lahore, N1 Other, X1 Other');
select id as open_bid from public.battles order by ends_at, id limit 1 \gset

-- a city-only battle
set role authenticated;
select t.as_user('15000000-0000-0000-0000-000000000001');
select t.is('CT2 a Lahore user starts a Lahore-only battle', t.err($q$insert into public.battles (id, kind, a, b, city, ends_at) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'album', '{"name":"X"}', '{"name":"Y"}', 'Lahore', now() + interval '1 day')$q$), 'ok');
select t.is('CT3 a Lahore user starts a Karachi-only battle', t.err($q$insert into public.battles (kind, a, b, city, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', 'Karachi', now() + interval '1 day')$q$), '42501');
select t.is('CT4 a user starts a battle for a city not on the list', t.err($q$insert into public.battles (kind, a, b, city, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', 'Atlantis', now() + interval '1 day')$q$), '42501');
reset role;
select t.is('CT5 the table itself refuses a city not on the list', t.err($q$insert into public.battles (kind, a, b, city, ends_at, created_by) values ('album', '{"name":"X"}', '{"name":"Y"}', 'Atlantis', now() + interval '1 day', null)$q$), '23514');
set role authenticated;
select t.is('CT6 a Lahore user votes in the Lahore-only battle', t.err($q$insert into public.votes (battle_id, side) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 0)$q$), 'ok');

select t.as_user('25000000-0000-0000-0000-000000000001');
select t.is('CT7 a Karachi user votes in the Lahore-only battle', t.err($q$insert into public.votes (battle_id, side) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 1)$q$), '42501');
select t.is('CT8 a Karachi user can still read its result', (select votes_a || '/' || votes_b from public.battles where id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'), '1/0');

select t.as_user('35000000-0000-0000-0000-000000000001');
select t.is('CT9 a user in Other votes in the Lahore-only battle', t.err($q$insert into public.votes (battle_id, side) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 0)$q$), '42501');
select t.is('CT10 a user in Other starts a Lahore-only battle', t.err($q$insert into public.battles (kind, a, b, city, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', 'Lahore', now() + interval '1 day')$q$), '42501');

-- votes in an open battle: Lahore 2 for A and 1 for B, Karachi one each
select t.as_user('15000000-0000-0000-0000-000000000001');
insert into public.votes (battle_id, side) values (:'open_bid', 0);
select t.as_user('15000000-0000-0000-0000-000000000002');
insert into public.votes (battle_id, side) values (:'open_bid', 0);
select t.as_user('15000000-0000-0000-0000-000000000003');
insert into public.votes (battle_id, side) values (:'open_bid', 1);
select t.as_user('25000000-0000-0000-0000-000000000001');
insert into public.votes (battle_id, side) values (:'open_bid', 1);
select t.as_user('25000000-0000-0000-0000-000000000002');
insert into public.votes (battle_id, side) values (:'open_bid', 0);

select t.is('CT11 the city split shows Lahore and hides Karachi with only 2 votes',
  (select string_agg(city || ' ' || votes_a || '/' || votes_b, ', ') from public.battle_city_split where battle_id = :'open_bid'), 'Lahore 2/1');
select t.is('CT12 the raw per-city counts cannot be read', t.err($q$select * from public.battle_city_votes$q$), '42501');
select t.is('CT13 city war lists only cities with 3 or more votes',
  (select string_agg(city || ' ' || votes || ' ' || voters, ', ') from public.city_war), 'Lahore 4 3');

-- moving city
select t.is('CT14 the first city change is free', t.err($q$update public.profiles set city = 'Lahore' where id = auth.uid()$q$), 'ok');
select t.is('CT15 and is saved', (select city from public.profiles where id = auth.uid()), 'Lahore');
reset role;
select t.is('CT16 an earlier vote keeps the city it was cast from',
  (select city from public.votes where user_id = '25000000-0000-0000-0000-000000000002' and battle_id = :'open_bid'), 'Karachi');
set role authenticated;
update public.profiles set city = 'Quetta' where id = '15000000-0000-0000-0000-000000000001';
reset role;
select t.is('CT17 nobody can change someone else''s city', (select city from public.profiles where id = '15000000-0000-0000-0000-000000000001'), 'Lahore');
set role authenticated;
select t.is('CT18 a second change within 30 days is refused', t.err($q$update public.profiles set city = 'Karachi' where id = auth.uid()$q$), 'P0001');
select t.is('CT19 and the city stays as it was', (select city from public.profiles where id = auth.uid()), 'Lahore');
select t.as_user('15000000-0000-0000-0000-000000000004');
select t.is('CT20 a city not on the list', t.err($q$update public.profiles set city = 'Atlantis' where id = auth.uid()$q$), '23514');

-- signed out
set role anon;
select t.as_user(null);
select t.is('CT21 signed out cannot read the city split', t.err($q$select * from public.battle_city_split$q$), '42501');
select t.is('CT22 signed out cannot read city war', t.err($q$select * from public.city_war$q$), '42501');
