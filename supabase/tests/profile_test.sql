-- Profiles: what you can change on your own, the limits on each field, picture versions,
-- who can see a profile, and the username check on the sign-up screen.
\ir _stub.sql
\ir ../schema.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('a6000000-0000-0000-0000-000000000001', 'ali@example.com', '{"name":"Ali","username":"ali","city":"Lahore"}'),
  ('b6000000-0000-0000-0000-000000000002', 'sara@example.com', '{"name":"Sara","username":"sara","city":"Lahore"}'),
  ('c6000000-0000-0000-0000-000000000003', 'zoe@example.com', '{}');

select t.is('PR1 a sign-up with no name takes it from the email', (select name from public.profiles where id = 'c6000000-0000-0000-0000-000000000003'), 'zoe');

set role authenticated;
select t.as_user('a6000000-0000-0000-0000-000000000001');

-- your own profile
select t.is('PR2 change your own name and bio', t.err($q$update public.profiles set name = 'Ali Khan', bio = 'loves slow songs' where id = auth.uid()$q$), 'ok');
select t.is('PR3 both are saved and the picture version stays 0', (select name || '|' || bio || '|' || avatar_v from public.profiles where id = auth.uid()), 'Ali Khan|loves slow songs|0');
update public.profiles set avatar = 'AAAA' where id = auth.uid();
select t.is('PR4 a new picture bumps the picture version', (select avatar_v from public.profiles where id = auth.uid()), 1);
update public.profiles set bio = 'still slow songs' where id = auth.uid();
select t.is('PR5 a bio-only change leaves the version alone', (select avatar_v from public.profiles where id = auth.uid()), 1);
select t.is('PR6 change your username by hand', t.err($q$update public.profiles set username = 'hacker' where id = auth.uid()$q$), '42501');
update public.profiles set bio = 'owned' where id = 'b6000000-0000-0000-0000-000000000002';
reset role;
select t.is('PR7 nobody can change someone else''s profile', (select coalesce(bio, '(none)') from public.profiles where id = 'b6000000-0000-0000-0000-000000000002'), '(none)');
set role authenticated;

-- field limits
select t.is('PR8 a bio of 81 characters', t.err($q$update public.profiles set bio = repeat('x', 81) where id = auth.uid()$q$), '23514');
select t.is('PR9 a bio of 80 characters', t.err($q$update public.profiles set bio = repeat('x', 80) where id = auth.uid()$q$), 'ok');
select t.is('PR10 a picture over 40,000 characters', t.err($q$update public.profiles set avatar = repeat('A', 40001) where id = auth.uid()$q$), '23514');
select t.is('PR11 a picture of 40,000 characters', t.err($q$update public.profiles set avatar = repeat('A', 40000) where id = auth.uid()$q$), 'ok');
select t.is('PR12 a blank name', t.err($q$update public.profiles set name = '   ' where id = auth.uid()$q$), '23514');
select t.is('PR13 a name of 41 characters', t.err($q$update public.profiles set name = repeat('n', 41) where id = auth.uid()$q$), '23514');

-- who can see it
select t.as_user('b6000000-0000-0000-0000-000000000002');
select t.is('PR14 a stranger cannot see your profile', (select count(*) from public.profiles where id = 'a6000000-0000-0000-0000-000000000001'), 0::bigint);
select t.as_user('a6000000-0000-0000-0000-000000000001');
insert into public.friendships (addressee) values ('b6000000-0000-0000-0000-000000000002');
select t.as_user('b6000000-0000-0000-0000-000000000002');
select t.is('PR15 someone you sent a request to sees your profile and picture',
  (select count(*) || ' ' || max(avatar_v) || ' ' || max(length(avatar)) from public.profiles where id = 'a6000000-0000-0000-0000-000000000001'), '1 2 40000');
select t.as_user('a6000000-0000-0000-0000-000000000001');
select t.is('PR15b but the sender does not see theirs until they accept', (select count(*) from public.profiles where id = 'b6000000-0000-0000-0000-000000000002'), 0::bigint);
reset role;
delete from public.action_log; -- picture changes are limited to 2 a minute
set role authenticated;
select t.as_user('a6000000-0000-0000-0000-000000000001');
update public.profiles set avatar = null where id = auth.uid();
select t.is('PR16 removing the picture bumps the version again', (select avatar_v || ' ' || (avatar is null) from public.profiles where id = auth.uid()), '3 true');

-- signed out
set role anon;
select t.as_user(null);
select t.is('PR17 signed out cannot read profiles', t.err($q$select * from public.profiles$q$), '42501');
select t.is('PR18 signed out can check a username: a taken one', public.username_available('ali'), false);
select t.is('PR19 a free one', public.username_available('zara_99'), true);
select t.is('PR20 an invalid one', public.username_available('No Spaces'), false);
