-- Push notifications: phones register their own Firebase address, nobody can read the list, and a new
-- message or friend request asks the Edge Function to push with the token and the kind only.
\ir _stub.sql
\ir ../schema.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('a0000000-0000-0000-0000-00000000000a', 'a@example.com', '{"name":"A","username":"aaa","city":"Lahore"}'),
  ('b0000000-0000-0000-0000-00000000000b', 'b@example.com', '{"name":"B","username":"bbb","city":"Karachi"}'),
  ('c0000000-0000-0000-0000-00000000000c', 'c@example.com', '{"name":"C","username":"ccc","city":"Lahore"}');
insert into public.friendships (requester, addressee, status)
  values ('a0000000-0000-0000-0000-00000000000a', 'b0000000-0000-0000-0000-00000000000b', 'accepted');

set role authenticated;
select t.as_user('a0000000-0000-0000-0000-00000000000a');

-- registering
select t.is('R1 register a phone', t.err($q$select public.register_device('token-A-phone-1-xxxxxxxxxxxxxxxx')$q$), 'ok');
select t.is('R2 the same phone again is fine', t.err($q$select public.register_device('token-A-phone-1-xxxxxxxxxxxxxxxx')$q$), 'ok');
select t.is('R3 a token that is too short', t.err($q$select public.register_device('short')$q$), '22023');
select t.is('R4 the app cannot read the token list', t.err($q$select * from public.device_tokens$q$), '42501');
select t.is('R5 the app cannot write the token list', t.err($q$insert into public.device_tokens (token, user_id) values ('token-direct-xxxxxxxxxxxxxxxxxx', 'a0000000-0000-0000-0000-00000000000a')$q$), '42501');
select t.is('R6 the app cannot read the push settings', t.err($q$select * from public.push_settings$q$), '42501');
select t.is('R7 the app cannot call send_push', t.err($q$select public.send_push('a0000000-0000-0000-0000-00000000000a', 'message')$q$), '42501');

select t.as_user(null);
select t.is('R8 not signed in', t.err($q$select public.register_device('token-nobody-xxxxxxxxxxxxxxxxxx')$q$), '28000');
select t.as_user('a0000000-0000-0000-0000-00000000000a');

-- five phones at most per account
select t.err(format($q$select public.register_device(%L)$q$, 'token-A-phone-' || g || '-xxxxxxxxxxxxxxxx')) from generate_series(2, 7) g;
reset role;
select t.is('R9 only the newest five phones are kept', (select count(*) from public.device_tokens where user_id = 'a0000000-0000-0000-0000-00000000000a'), 5::bigint);
select t.is('R10 the oldest was dropped', (select count(*) from public.device_tokens where token = 'token-A-phone-1-xxxxxxxxxxxxxxxx'), 0::bigint);
set role authenticated;

-- a phone changes hands when someone else signs in on it
select t.as_user('b0000000-0000-0000-0000-00000000000b');
select t.is('R11 B signs in on A''s phone', t.err($q$select public.register_device('token-A-phone-7-xxxxxxxxxxxxxxxx')$q$), 'ok');
reset role;
select t.is('R12 that phone is now B''s', (select user_id from public.device_tokens where token = 'token-A-phone-7-xxxxxxxxxxxxxxxx'), 'b0000000-0000-0000-0000-00000000000b'::uuid);
set role authenticated;

-- removing
select t.as_user('a0000000-0000-0000-0000-00000000000a');
select t.is('R13 A removes a phone', t.err($q$select public.unregister_device('token-A-phone-6-xxxxxxxxxxxxxxxx')$q$), 'ok');
select t.is('R14 A cannot remove B''s phone', t.err($q$select public.unregister_device('token-A-phone-7-xxxxxxxxxxxxxxxx')$q$), 'ok');
reset role;
select t.is('R15 B''s phone is still there', (select count(*) from public.device_tokens where token = 'token-A-phone-7-xxxxxxxxxxxxxxxx'), 1::bigint);
select t.is('R16 A''s removed phone is gone', (select count(*) from public.device_tokens where token = 'token-A-phone-6-xxxxxxxxxxxxxxxx'), 0::bigint);

-- a flood of setups is refused
set role authenticated;
select t.as_user('c0000000-0000-0000-0000-00000000000c');
select t.is('R17 too many setups in a minute',
  (select count(*) filter (where t.err(format($q$select public.register_device(%L)$q$, 'token-C-phone-' || g || '-xxxxxxxxxxxxxxxx')) = 'P0001') > 0
   from generate_series(1, 15) g), true);
reset role;
delete from public.device_tokens where user_id = 'c0000000-0000-0000-0000-00000000000c';

-- sending: off until the owner fills in the settings
insert into public.messages (sender, recipient, body)
  values ('b0000000-0000-0000-0000-00000000000b', 'a0000000-0000-0000-0000-00000000000a', 'hello');
select t.is('S1 no settings, no push', (select count(*) from net.calls), 0::bigint);

select t.is('S2 a short secret is refused', t.err($q$insert into public.push_settings (url, secret) values ('https://x.example/push', 'short')$q$), '23514');
select t.is('S3 a plain http address is refused', t.err($q$insert into public.push_settings (url, secret) values ('http://x.example/push', 'a-long-enough-secret-value-123')$q$), '23514');
insert into public.push_settings (url, secret) values ('https://x.example/functions/v1/push', 'a-long-enough-secret-value-123');

insert into public.messages (sender, recipient, body)
  values ('b0000000-0000-0000-0000-00000000000b', 'a0000000-0000-0000-0000-00000000000a', 'secret words that must not leave');
select t.is('S4 a new message pushes once', (select count(*) from net.calls), 1::bigint);
select t.is('S5 to the right address', (select url from net.calls order by id desc limit 1), 'https://x.example/functions/v1/push');
select t.is('S6 with the shared secret', (select headers ->> 'x-push-secret' from net.calls order by id desc limit 1), 'a-long-enough-secret-value-123');
select t.is('S7 the kind is message', (select body ->> 'kind' from net.calls order by id desc limit 1), 'message');
select t.is('S8 all of A''s phones are in it', (select jsonb_array_length(body -> 'tokens') from net.calls order by id desc limit 1), 4::int);
select t.is('S9 nothing but tokens and kind is sent', (select array(select jsonb_object_keys(body) order by 1) from net.calls order by id desc limit 1), array['kind', 'tokens']);
select t.is('S10 the words never leave the database', (select count(*) from net.calls where body::text like '%secret words%'), 0::bigint);

insert into public.messages (sender, recipient, body)
  values ('a0000000-0000-0000-0000-00000000000a', 'b0000000-0000-0000-0000-00000000000b', 'hi back');
select t.is('S11 B has one phone, so B is pushed too', (select count(*) from net.calls), 2::bigint);

insert into public.messages (sender, recipient, body)
  values ('a0000000-0000-0000-0000-00000000000a', 'c0000000-0000-0000-0000-00000000000c', 'anyone there');
select t.is('S12 someone with no phone registered gets no push', (select count(*) from net.calls), 2::bigint);

-- friend requests push the person asked, not the one asking
insert into public.friendships (requester, addressee, status)
  values ('c0000000-0000-0000-0000-00000000000c', 'a0000000-0000-0000-0000-00000000000a', 'pending');
select t.is('S13 a request pushes the one asked', (select count(*) from net.calls where body ->> 'kind' = 'request'), 1::bigint);
select t.is('S14 with A''s phones', (select jsonb_array_length(body -> 'tokens') from net.calls where body ->> 'kind' = 'request'), 4::int);

-- a problem with the push must never stop a message
alter function net.http_post(text, jsonb, jsonb, jsonb, int) rename to http_post_off;
select t.is('S15 a broken sender does not stop a message',
  t.err($q$insert into public.messages (sender, recipient, body) values ('b0000000-0000-0000-0000-00000000000b', 'a0000000-0000-0000-0000-00000000000a', 'still arrives')$q$), 'ok');
alter function net.http_post_off(text, jsonb, jsonb, jsonb, int) rename to http_post;

-- deleting an account removes its phones
select t.err($q$delete from auth.users where id = 'a0000000-0000-0000-0000-00000000000a'$q$);
select t.is('S16 an account''s phones go with it', (select count(*) from public.device_tokens where user_id = 'a0000000-0000-0000-0000-00000000000a'), 0::bigint);
