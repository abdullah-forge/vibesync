-- Friends, chat and blocking: usernames at sign-up, search, requests, messages, taste match,
-- and what a block takes away.
\ir _stub.sql
\ir ../schema.sql
\ir ../seed.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('a7000000-0000-0000-0000-000000000001', 'ali@example.com', '{"name":"Ali Khan","username":"ali.k","city":"Lahore"}'),
  ('b7000000-0000-0000-0000-000000000002', 'sara@example.com', '{"name":"Sara","username":"ali.k","city":"Lahore"}'),
  ('c7000000-0000-0000-0000-000000000003', 'cy@example.com', '{"name":"Cy Twombly","username":"A B","city":"Karachi"}'),
  ('d7000000-0000-0000-0000-000000000004', 'dee@example.com', '{"name":"Dee"}'),
  ('e7000000-0000-0000-0000-000000000005', 'x@example.com', '{"name":"!!","username":"xy"}');
-- 31 more people for the cap on waiting requests
insert into auth.users (id, email, raw_user_meta_data)
  select ('f' || lpad(g::text, 7, '0') || '-0000-0000-0000-000000000007')::uuid, 'p' || g || '@example.com', jsonb_build_object('name', 'Pz' || g)
  from generate_series(1, 31) g;

-- usernames at sign-up
select t.is('SO1 the first to ask for a username gets it', (select username from public.profiles where id = 'a7000000-0000-0000-0000-000000000001'), 'ali.k');
select t.is('SO2 everyone else gets a valid username, all different',
  (select count(distinct username) = count(*) and bool_and(username ~ '^[a-z0-9_.]{3,20}$') from public.profiles), true);
select t.is('SO3 a name with no letters or digits gets a username starting with user', (select username ~ '^user' from public.profiles where id = 'e7000000-0000-0000-0000-000000000005'), true);
select t.is('SO4 only a username asked for and given counts as picked', (select string_agg(name, ', ') from public.profiles where username_picked), 'Ali Khan');

-- Ali and Sara vote in four battles and agree on two; Cy votes in one.
select id as b1 from public.battles order by ends_at, id offset 0 limit 1 \gset
select id as b2 from public.battles order by ends_at, id offset 1 limit 1 \gset
select id as b3 from public.battles order by ends_at, id offset 2 limit 1 \gset
select id as b4 from public.battles order by ends_at, id offset 3 limit 1 \gset
set role authenticated;
select t.as_user('a7000000-0000-0000-0000-000000000001');
insert into public.votes (battle_id, side) values (:'b1', 0), (:'b2', 0), (:'b3', 1), (:'b4', 0);
select t.as_user('b7000000-0000-0000-0000-000000000002');
insert into public.votes (battle_id, side) values (:'b1', 0), (:'b2', 1), (:'b3', 1), (:'b4', 1);
select t.as_user('c7000000-0000-0000-0000-000000000003');
insert into public.votes (battle_id, side) values (:'b1', 1);

-- search and requests
select t.as_user('a7000000-0000-0000-0000-000000000001');
select t.is('SO5 before any request you see only your own profile', (select count(*) from public.profiles), 1::bigint);
select t.is('SO6 search finds people by the start of a name', (select string_agg(name, ', ') from public.search_people('sa')), 'Sara');
select t.is('SO7 search never returns yourself', (select count(*) from public.search_people('al')), 0::bigint);
select t.is('SO8 one letter is too short to search', (select count(*) from public.search_people('s')), 0::bigint);
select t.is('SO9 taste match with a stranger shows nothing', (select shared || '/' || agreed from public.taste_match('b7000000-0000-0000-0000-000000000002')), '0/0');
select t.is('SO10 send a friend request', t.err($q$insert into public.friendships (addressee) values ('b7000000-0000-0000-0000-000000000002')$q$), 'ok');
select t.is('SO11 sending a request does not open their profile', (select count(*) from public.profiles), 1::bigint);
select t.is('SO11b the waiting list shows name and city only', (select username || ' ' || city from public.my_sent_requests()), 'sara Lahore');
select t.is('SO12 a request to yourself', t.err($q$insert into public.friendships (addressee) values ('a7000000-0000-0000-0000-000000000001')$q$), '23514');
select t.is('SO13 a request sent as already accepted', t.err($q$insert into public.friendships (addressee, status) values ('c7000000-0000-0000-0000-000000000003', 'accepted')$q$), '42501');
select t.is('SO14 a request in someone else''s name', t.err($q$insert into public.friendships (requester, addressee) values ('c7000000-0000-0000-0000-000000000003', 'd7000000-0000-0000-0000-000000000004')$q$), '42501');
select t.is('SO15 a message before the request is accepted', t.err($q$insert into public.messages (recipient, body) values ('b7000000-0000-0000-0000-000000000002', 'hi')$q$), '42501');

select t.as_user('b7000000-0000-0000-0000-000000000002');
select t.is('SO16 the person asked can see the sender''s profile', (select count(*) from public.profiles), 2::bigint);
select t.is('SO17 asking back the other way is a duplicate', t.err($q$insert into public.friendships (addressee) values ('a7000000-0000-0000-0000-000000000001')$q$), '23505');

select t.as_user('a7000000-0000-0000-0000-000000000001');
update public.friendships set status = 'accepted';
select t.is('SO18 the sender cannot accept their own request', (select status from public.friendships), 'pending');

select t.as_user('c7000000-0000-0000-0000-000000000003');
select t.is('SO19 an outsider sees no friendships', (select count(*) from public.friendships), 0::bigint);
delete from public.friendships;
reset role;
select t.is('SO20 and cannot delete them', (select count(*) from public.friendships), 1::bigint);
set role authenticated;

select t.as_user('b7000000-0000-0000-0000-000000000002');
select t.is('SO21 the person asked cannot rewrite who sent it', t.err($q$update public.friendships set requester = 'd7000000-0000-0000-0000-000000000004'$q$), '42501');
update public.friendships set status = 'accepted';
select t.is('SO22 the person asked accepts', (select status from public.friendships), 'accepted');
select t.as_user('a7000000-0000-0000-0000-000000000001');
select t.is('SO22b once accepted the sender sees their profile', (select count(*) from public.profiles), 2::bigint);
select t.is('SO22c and it leaves the waiting list', (select count(*) from public.my_sent_requests()), 0::bigint);
select t.as_user('b7000000-0000-0000-0000-000000000002');
select t.is('SO23 are_friends answers about your own friendships', public.are_friends('a7000000-0000-0000-0000-000000000001', 'b7000000-0000-0000-0000-000000000002'), true);
select t.is('SO24a battles still open do not count yet', (select shared || '/' || agreed from public.taste_match('a7000000-0000-0000-0000-000000000001')), '0/0');
reset role;
update public.battles set ends_at = now() - interval '2 days';
set role authenticated;
select t.as_user('b7000000-0000-0000-0000-000000000002');
select t.is('SO24 taste match between friends counts shared and agreed battles', (select shared || '/' || agreed from public.taste_match('a7000000-0000-0000-0000-000000000001')), '4/2');

select t.as_user('a7000000-0000-0000-0000-000000000001');
select t.is('SO25 and gives the same from the other side', (select shared || '/' || agreed from public.taste_match('b7000000-0000-0000-0000-000000000002')), '4/2');
select t.is('SO26 a non-friend''s votes stay private', (select shared || '/' || agreed from public.taste_match('c7000000-0000-0000-0000-000000000003')), '0/0');

-- messages
select t.is('SO27 message a friend', t.err($q$insert into public.messages (recipient, body) values ('b7000000-0000-0000-0000-000000000002', 'hello sara')$q$), 'ok');
select t.is('SO28 message someone who is not a friend', t.err($q$insert into public.messages (recipient, body) values ('c7000000-0000-0000-0000-000000000003', 'hi cy')$q$), '42501');
select t.is('SO29 a message in someone else''s name', t.err($q$insert into public.messages (sender, recipient, body) values ('c7000000-0000-0000-0000-000000000003', 'b7000000-0000-0000-0000-000000000002', 'fake')$q$), '42501');
select t.is('SO30 an empty message', t.err($q$insert into public.messages (recipient, body) values ('b7000000-0000-0000-0000-000000000002', '')$q$), '23514');
select t.is('SO31 a message over 1,000 characters', t.err($q$insert into public.messages (recipient, body) values ('b7000000-0000-0000-0000-000000000002', repeat('x', 1001))$q$), '23514');
delete from public.messages;
select t.is('SO32 the sender cannot delete it from the inbox', (select count(*) from public.messages), 1::bigint);

select t.as_user('c7000000-0000-0000-0000-000000000003');
select t.is('SO33 an outsider reads no messages', (select count(*) from public.messages), 0::bigint);
select t.is('SO34 are_friends will not answer about other people', public.are_friends('a7000000-0000-0000-0000-000000000001', 'b7000000-0000-0000-0000-000000000002'), false);

select t.as_user('b7000000-0000-0000-0000-000000000002');
select t.is('SO35 the recipient reads the message', (select count(*) from public.messages), 1::bigint);
delete from public.messages;
select t.is('SO36 and clears it once saved on the phone', (select count(*) from public.messages), 0::bigint);
insert into public.messages (recipient, body, created_at) values ('a7000000-0000-0000-0000-000000000001', 'bye', '2099-01-01');
select t.is('SO37 a message sent with a date in 2099 gets the server''s time', (select created_at < now() + interval '1 minute' from public.messages), true);

-- blocking
select public.block_user('a7000000-0000-0000-0000-000000000001');
select t.is('SO38 a block ends the friendship', (select count(*) from public.friendships), 0::bigint);
select t.is('SO39 and wipes the undelivered message', (select count(*) from public.messages), 0::bigint);
select t.is('SO40 and is recorded', (select count(*) from public.blocks), 1::bigint);
select t.is('SO41 your blocked list shows who you blocked', (select string_agg(name, ', ') from public.my_blocked()), 'Ali Khan');

select t.as_user('a7000000-0000-0000-0000-000000000001');
select t.is('SO42 the blocked person''s own list is empty', (select count(*) from public.my_blocked()), 0::bigint);
select t.is('SO43 the blocked person cannot find you', (select count(*) from public.search_people('sa')), 0::bigint);
select t.is('SO44 or send you a request', t.err($q$insert into public.friendships (addressee) values ('b7000000-0000-0000-0000-000000000002')$q$), '42501');
select t.is('SO45 or message you', t.err($q$insert into public.messages (recipient, body) values ('b7000000-0000-0000-0000-000000000002', 'please')$q$), '42501');
select t.is('SO46 or see who blocked them', (select count(*) from public.blocks), 0::bigint);
select public.unblock_user('b7000000-0000-0000-0000-000000000002');

select t.as_user('b7000000-0000-0000-0000-000000000002');
select t.is('SO47 the blocked person cannot lift the block', (select count(*) from public.my_blocked()), 1::bigint);
select public.unblock_user('a7000000-0000-0000-0000-000000000001');
select t.is('SO48 the one who blocked can unblock', (select count(*) from public.my_blocked()), 0::bigint);
select t.is('SO49 and can find them again', (select string_agg(name, ', ') from public.search_people('al')), 'Ali Khan');
select t.is('SO50 the friendship stays gone, so taste match shows nothing', (select shared || '/' || agreed from public.taste_match('a7000000-0000-0000-0000-000000000001')), '0/0');

-- at most 30 requests waiting at once (the rate limit log is cleared in between)
select t.as_user('d7000000-0000-0000-0000-000000000004');
do $$ begin
  for i in 1..10 loop
    insert into public.friendships (addressee) values (('f' || lpad(i::text, 7, '0') || '-0000-0000-0000-000000000007')::uuid);
  end loop;
end $$;
reset role;
delete from public.action_log;
set role authenticated;
select t.as_user('d7000000-0000-0000-0000-000000000004');
do $$ begin
  for i in 11..20 loop
    insert into public.friendships (addressee) values (('f' || lpad(i::text, 7, '0') || '-0000-0000-0000-000000000007')::uuid);
  end loop;
end $$;
reset role;
delete from public.action_log;
set role authenticated;
select t.as_user('d7000000-0000-0000-0000-000000000004');
do $$ begin
  for i in 21..30 loop
    insert into public.friendships (addressee) values (('f' || lpad(i::text, 7, '0') || '-0000-0000-0000-000000000007')::uuid);
  end loop;
end $$;
select t.is('SO51 thirty requests can wait at once', (select count(*) from public.friendships where requester = auth.uid() and status = 'pending'), 30::bigint);
reset role;
delete from public.action_log;
set role authenticated;
select t.as_user('d7000000-0000-0000-0000-000000000004');
select t.is('SO52 the 31st is refused', t.err($q$insert into public.friendships (addressee) values ('f0000031-0000-0000-0000-000000000007')$q$), '42501');

-- signed out
set role anon;
select t.as_user(null);
select t.is('SO53 signed out cannot read friendships', t.err($q$select * from public.friendships$q$), '42501');
select t.is('SO54 signed out cannot read messages', t.err($q$select * from public.messages$q$), '42501');
select t.is('SO55 signed out cannot search', t.err($q$select * from public.search_people('sa')$q$), '42501');
select t.is('SO56 signed out cannot use taste match', t.err($q$select * from public.taste_match('b7000000-0000-0000-0000-000000000002')$q$), '42501');
