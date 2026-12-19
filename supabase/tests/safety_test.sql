-- Reports hide a battle once three people flag it, and deleting an account removes the person
-- but keeps vote totals and confirmed coffees.
\ir _stub.sql
\ir ../schema.sql
\ir ../seed.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('a9000000-0000-0000-0000-000000000001', 'ali@example.com', '{"name":"Ali","username":"ali","city":"Lahore"}'),
  ('b9000000-0000-0000-0000-000000000002', 'sara@example.com', '{"name":"Sara","username":"sara","city":"Lahore"}'),
  ('c9000000-0000-0000-0000-000000000003', 'cy@example.com', '{"name":"Cy","username":"cy_x","city":"Karachi"}'),
  ('d9000000-0000-0000-0000-000000000004', 'dee@example.com', '{"name":"Dee","username":"dee","city":"Karachi"}');

set role authenticated;
select t.as_user('b9000000-0000-0000-0000-000000000002');
insert into public.battles (kind, a, b, ends_at) values ('song', '{"name":"Bad A"}', '{"name":"Bad B"}', now() + interval '1 day');
select id as bad from public.battles where a ->> 'name' = 'Bad A' \gset

-- reports
select t.as_user('a9000000-0000-0000-0000-000000000001');
select t.is('SF1 report a battle', t.err(format($q$insert into public.reports (target_kind, target_id, reason) values ('battle', %L, 'spam')$q$, :'bad')), 'ok');
select t.is('SF2 report the same battle twice', t.err(format($q$insert into public.reports (target_kind, target_id, reason) values ('battle', %L, 'spam')$q$, :'bad')), '23505');
select t.is('SF3 reports cannot be read in the app', (select count(*) from public.reports), 0::bigint);
select t.is('SF4 a report in someone else''s name', t.err($q$insert into public.reports (reporter, target_kind, target_id, reason) values ('c9000000-0000-0000-0000-000000000003', 'user', 'b9000000-0000-0000-0000-000000000002', 'spam')$q$), '42501');
select t.as_user('c9000000-0000-0000-0000-000000000003');
insert into public.reports (target_kind, target_id, reason) values ('battle', :'bad', 'harassment');
select t.as_user('d9000000-0000-0000-0000-000000000004');
insert into public.reports (target_kind, target_id, reason, note) values ('battle', :'bad', 'other', 'rude names');
select t.as_user('a9000000-0000-0000-0000-000000000001');
select t.is('SF5a three reports from accounts made today do not hide it', (select count(*) from public.battles where id = :'bad'), 1::bigint);
reset role;
update public.profiles set created_at = now() - interval '4 days'
  where id in ('a9000000-0000-0000-0000-000000000001', 'c9000000-0000-0000-0000-000000000003', 'd9000000-0000-0000-0000-000000000004');
select id as seeded from public.battles where created_by is null limit 1 \gset
delete from public.action_log;
set role authenticated;
select t.as_user('a9000000-0000-0000-0000-000000000001');
insert into public.reports (target_kind, target_id, reason) values ('battle', :'seeded', 'spam');
select t.as_user('c9000000-0000-0000-0000-000000000003');
insert into public.reports (target_kind, target_id, reason) values ('battle', :'seeded', 'spam');
select t.as_user('d9000000-0000-0000-0000-000000000004');
insert into public.reports (target_kind, target_id, reason) values ('battle', :'seeded', 'spam');
-- a fourth report on the bad battle, now that the three reporters are established
reset role;
delete from public.reports where target_id = :'bad' and reporter = 'd9000000-0000-0000-0000-000000000004';
set role authenticated;
select t.as_user('d9000000-0000-0000-0000-000000000004');
insert into public.reports (target_kind, target_id, reason, note) values ('battle', :'bad', 'other', 'rude names');
select t.is('SF5b a battle you seeded is never hidden by reports', (select count(*) from public.battles where id = :'seeded'), 1::bigint);
select t.as_user('a9000000-0000-0000-0000-000000000001');
select t.is('SF5 three established reporters hide the battle', (select count(*) from public.battles where id = :'bad'), 0::bigint);
select t.as_user('b9000000-0000-0000-0000-000000000002');
select t.is('SF6 its creator still sees it', (select count(*) from public.battles where id = :'bad'), 1::bigint);

set role anon;
select t.as_user(null);
select t.is('SF7 signed out cannot report', t.err($q$insert into public.reports (target_kind, target_id, reason) values ('user', 'b9000000-0000-0000-0000-000000000002', 'spam')$q$), '42501');
select t.is('SF8 signed out cannot delete an account', t.err($q$select public.delete_my_account()$q$), '42501');

-- deleting an account: Sara has a friend, a waiting message, a vote and a confirmed coffee
set role authenticated;
select t.as_user('a9000000-0000-0000-0000-000000000001');
insert into public.friendships (addressee) values ('b9000000-0000-0000-0000-000000000002');
select t.as_user('b9000000-0000-0000-0000-000000000002');
update public.friendships set status = 'accepted';
insert into public.messages (recipient, body) values ('a9000000-0000-0000-0000-000000000001', 'bye');
select id as seed_battle from public.battles where created_by is null and kind = 'album' order by ends_at, id limit 1 \gset
insert into public.votes (battle_id, side) values (:'seed_battle', 0);
insert into public.donations (amount, method, show_name) values (500, 'raast', true);
reset role;
update public.donations set status = 'confirmed';
select votes_a + votes_b as votes_before from public.battles where id = :'seed_battle' \gset
set role authenticated;
select t.is('SF9 delete my account', t.err($q$select public.delete_my_account()$q$), 'ok');

reset role;
select t.is('SF10 the profile is gone', (select count(*) from public.profiles where id = 'b9000000-0000-0000-0000-000000000002'), 0::bigint);
select t.is('SF11 the friendship is gone', (select count(*) from public.friendships), 0::bigint);
select t.is('SF12 the waiting message is gone', (select count(*) from public.messages), 0::bigint);
select t.is('SF13 the vote is gone', (select count(*) from public.votes where user_id = 'b9000000-0000-0000-0000-000000000002'), 0::bigint);
select t.is('SF14 the login is gone', (select count(*) from auth.users where id = 'b9000000-0000-0000-0000-000000000002'), 0::bigint);
select t.is('SF15 vote totals keep their numbers', (select votes_a + votes_b from public.battles where id = :'seed_battle'), :votes_before);
select t.is('SF16 the confirmed coffee stays on the wall as Anonymous', (select string_agg(name || ' ' || city || ' ' || amount, ', ') from public.donation_wall), 'Anonymous Lahore 500');
select t.is('SF17 and on the city board', (select string_agg(city || ' ' || total || ' ' || donors, ', ') from public.city_donations), 'Lahore 500 1');
select t.is('SF18 a battle they started stays, without their name', (select count(*) || ' ' || bool_and(created_by is null) from public.battles where id = :'bad'), '1 true');
