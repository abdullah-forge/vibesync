-- New accounts: email sign-up keeps the username asked for; Google sign-in gets a name from
-- Google, a made-up username it may swap once, and city Other until picked.
\ir _stub.sql
\ir ../schema.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('e0000000-0000-0000-0000-00000000000e', 'sara@example.com', '{"name":"Sara","username":"sara.k","city":"Lahore"}'),
  ('90000000-0000-0000-0000-000000000009', 'ali.raza@gmail.example', '{"full_name":"Ali Raza","avatar_url":"https://x.example/a.png","email_verified":true}'),
  ('70000000-0000-0000-0000-000000000007', 'taken@example.com', '{"name":"Copy","username":"sara.k"}');

select t.is('U1 email sign-up keeps the username', (select username || ':' || username_picked from public.profiles where name = 'Sara'), 'sara.k:true');
select t.is('U2 Google name comes from full_name', (select name from public.profiles where id = '90000000-0000-0000-0000-000000000009'), 'Ali Raza');
select t.is('U3 Google user gets a made-up username, not yet picked', (select username ~ '^aliraza' and not username_picked from public.profiles where id = '90000000-0000-0000-0000-000000000009'), true);
select t.is('U4 Google user starts in city Other', (select city from public.profiles where id = '90000000-0000-0000-0000-000000000009'), 'Other');
select t.is('U5 a taken username is swapped and left open to pick', (select username <> 'sara.k' and not username_picked from public.profiles where id = '70000000-0000-0000-0000-000000000007'), true);

set role authenticated;
select t.as_user('90000000-0000-0000-0000-000000000009');
select t.is('U6 an invalid username is refused', public.claim_username('Ali Raza!'), false);
select t.is('U7 a taken username is refused', public.claim_username('sara.k'), false);
select t.is('U8 a free one is claimed', public.claim_username('  Ali.Raza '), true);
select t.is('U9 and saved in lower case', (select username from public.profiles where id = '90000000-0000-0000-0000-000000000009'), 'ali.raza');
select t.is('U10 only once', public.claim_username('ali.r'), false);
select t.is('U11 cannot set the flag by hand', t.err($q$update public.profiles set username_picked = false where id = auth.uid()$q$), '42501');
select t.is('U12 first city pick is allowed', t.err($q$update public.profiles set city = 'Karachi' where id = auth.uid()$q$), 'ok');

select t.as_user('e0000000-0000-0000-0000-00000000000e');
select t.is('U13 an email user who picked at sign-up cannot swap', public.claim_username('sara.new'), false);

select t.as_user('70000000-0000-0000-0000-000000000007');
select t.is('U14 keeping the made-up name also counts as picking', public.claim_username((select username from public.profiles where id = auth.uid())), true);

set role anon;
select t.as_user(null);
select t.is('U15 signed out cannot claim', t.err($q$select public.claim_username('ghost')$q$), '42501');
