-- Rate limits that hold even when rows are deleted afterwards.
\ir _stub.sql
\ir ../schema.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('a1000000-0000-0000-0000-000000000001', 'a@example.com', '{"name":"A","username":"aaa","city":"Lahore"}'),
  ('b1000000-0000-0000-0000-000000000001', 'b@example.com', '{"name":"B","username":"bbb","city":"Lahore"}');
insert into auth.users (id, email, raw_user_meta_data)
  select ('c' || lpad(g::text, 7, '0') || '-0000-0000-0000-000000000001')::uuid, 'c' || g || '@example.com', jsonb_build_object('name', 'C' || g)
  from generate_series(1, 12) g;
insert into public.friendships (requester, addressee, status) values
  ('a1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'accepted');
delete from public.action_log;

set role authenticated;
select t.as_user('a1000000-0000-0000-0000-000000000001');

-- messages
do $$ begin
  for i in 1..30 loop
    insert into public.messages (recipient, body) values ('b1000000-0000-0000-0000-000000000001', 'hi ' || i);
  end loop;
end $$;
reset role;
select t.is('M1 thirty messages in a minute go through', (select count(*) from public.action_log), 30::bigint);
set role authenticated;
select t.is('M2 the 31st in the same minute is refused', t.err($q$insert into public.messages (recipient, body) values ('b1000000-0000-0000-0000-000000000001', 'one more')$q$), 'P0001');
select t.as_user('b1000000-0000-0000-0000-000000000001');
delete from public.messages;
select t.as_user('a1000000-0000-0000-0000-000000000001');
select t.is('M3 deleting the delivered messages does not reset it', t.err($q$insert into public.messages (recipient, body) values ('b1000000-0000-0000-0000-000000000001', 'again')$q$), 'P0001');
reset role;
update public.action_log set at = now() - interval '2 minutes';
insert into public.action_log (who, kind, at)
  select 'a1000000-0000-0000-0000-000000000001', 'message', now() - interval '2 minutes' from generate_series(1, 969);
set role authenticated;
select t.is('M4 a new minute allows one more', t.err($q$insert into public.messages (recipient, body) values ('b1000000-0000-0000-0000-000000000001', 'later')$q$), 'ok');
select t.is('M5 but not past 1,000 in a day', t.err($q$insert into public.messages (recipient, body) values ('b1000000-0000-0000-0000-000000000001', 'and later')$q$), 'P0001');
reset role;
update public.action_log set at = now() - interval '25 hours';
set role authenticated;
select t.is('M6 a day later it opens again', t.err($q$insert into public.messages (recipient, body) values ('b1000000-0000-0000-0000-000000000001', 'next day')$q$), 'ok');
reset role;
select t.is('M7 and the old lines are cleared out', (select count(*) from public.action_log where kind = 'message' and at < now() - interval '1 day'), 0::bigint);
set role authenticated;

-- friend requests
do $$ begin
  for i in 1..10 loop
    insert into public.friendships (addressee) values (('c' || lpad(i::text, 7, '0') || '-0000-0000-0000-000000000001')::uuid);
  end loop;
end $$;
select t.is('F1 the 11th request in a minute is refused', t.err($q$insert into public.friendships (addressee) values ('c0000011-0000-0000-0000-000000000001')$q$), 'P0001');

-- battles: making and deleting fresh ones does not get around ten a day
do $$ begin
  for i in 1..5 loop
    insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '1 day');
  end loop;
end $$;
select t.is('B1 the 6th battle in a minute is refused', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '1 day')$q$), 'P0001');
reset role;
update public.action_log set at = now() - interval '2 minutes' where kind = 'battle';
set role authenticated;
do $$ begin
  for i in 1..5 loop
    insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '1 day');
  end loop;
end $$;
delete from public.battles where created_by = auth.uid();
select t.is('B2 all ten deleted again', (select count(*) from public.battles where created_by = auth.uid()), 0::bigint);
reset role;
update public.action_log set at = now() - interval '2 minutes' where kind = 'battle';
set role authenticated;
select t.is('B3 an 11th battle that day is still refused', t.err($q$insert into public.battles (kind, a, b, ends_at) values ('album', '{"name":"X"}', '{"name":"Y"}', now() + interval '1 day')$q$), 'P0001');

-- coffee pledges: withdraw and pledge again is capped too
do $$ begin
  for i in 1..5 loop
    insert into public.donations (amount, method) values (249, 'jazzcash');
  end loop;
end $$;
delete from public.donations where user_id = auth.uid();
select t.is('D1 a 6th pledge in a minute is refused even after withdrawing', t.err($q$insert into public.donations (amount, method) values (249, 'jazzcash')$q$), 'P0001');

-- the log is out of reach
select t.is('X1 the app cannot read the log', t.err($q$select * from public.action_log$q$), '42501');
select t.is('X2 the app cannot use up someone else''s allowance', t.err($q$select public.take_quota('b1000000-0000-0000-0000-000000000001', 'message', 1, 1, 'x')$q$), '42501');
select t.is('X3 the app cannot write to the log', t.err($q$insert into public.action_log (who, kind) values (auth.uid(), 'message')$q$), '42501');
set role anon;
select t.as_user(null);
select t.is('X4 signed out cannot call it either', t.err($q$select public.take_quota('b1000000-0000-0000-0000-000000000001', 'message', 1, 1, 'x')$q$), '42501');
