-- Coffee pledges: the app only records them, the owner confirms them by hand, and the boards
-- and the supporter ring count confirmed pledges only.
\ir _stub.sql
\ir ../schema.sql

insert into auth.users (id, email, raw_user_meta_data) values
  ('a8000000-0000-0000-0000-000000000001', 'ali@example.com', '{"name":"Ali Khan","username":"ali","city":"Lahore"}'),
  ('b8000000-0000-0000-0000-000000000002', 'sara@example.com', '{"name":"Sara","username":"sara","city":"Karachi"}'),
  ('c8000000-0000-0000-0000-000000000003', 'cy@example.com', '{"name":"Cy","username":"cy_x","city":"Atlantis"}');

set role authenticated;
select t.as_user('a8000000-0000-0000-0000-000000000001');

-- adding a pledge
select t.is('CF1 add a pledge', t.err($q$insert into public.donations (amount, method, show_name, city) values (500, 'jazzcash', true, 'Karachi')$q$), 'ok');
select t.is('CF2 it waits as pending, under the donor''s own city whatever the app sent', (select city || ' ' || status from public.donations), 'Lahore pending');
select t.is('CF3 a pledge sent as already confirmed', t.err($q$insert into public.donations (amount, method, status) values (500, 'raast', 'confirmed')$q$), '42501');
select t.is('CF4 a pledge sent with a confirmation time', t.err($q$insert into public.donations (amount, method, confirmed_at) values (500, 'raast', now())$q$), '42501');
select t.is('CF5 under Rs 10', t.err($q$insert into public.donations (amount, method) values (5, 'jazzcash')$q$), '23514');
select t.is('CF6 over Rs 1,000,000', t.err($q$insert into public.donations (amount, method) values (2000000, 'jazzcash')$q$), '23514');
select t.is('CF7 a payment method not on the list', t.err($q$insert into public.donations (amount, method) values (100, 'paypal')$q$), '23514');
select t.is('CF8 a pledge in someone else''s name', t.err($q$insert into public.donations (user_id, amount, method) values ('b8000000-0000-0000-0000-000000000002', 100, 'raast')$q$), '42501');

-- at most five waiting at once (the rate limit log is cleared so this cap is what refuses)
do $$ begin
  for i in 0..3 loop
    insert into public.donations (amount, method) values (200 + 10 * i, 'easypaisa');
  end loop;
end $$;
select t.is('CF9 five pledges can wait at once', (select count(*) from public.donations), 5::bigint);
reset role;
delete from public.action_log;
set role authenticated;
select t.as_user('a8000000-0000-0000-0000-000000000001');
select t.is('CF10 a sixth waiting pledge is refused', t.err($q$insert into public.donations (amount, method) values (240, 'easypaisa')$q$), '42501');
update public.donations set status = 'confirmed';
select t.is('CF11 the donor cannot confirm their own pledge', (select count(*) from public.donations where status = 'confirmed'), 0::bigint);
delete from public.donations where amount = 230;
select t.is('CF12 a pending pledge can be withdrawn', (select count(*) from public.donations), 4::bigint);

select t.as_user('b8000000-0000-0000-0000-000000000002');
select t.is('CF13 nobody sees anyone else''s pledges', (select count(*) from public.donations), 0::bigint);
select t.is('CF14 a second donor pledges without their name', t.err($q$insert into public.donations (amount, method) values (300, 'raast')$q$), 'ok');
delete from public.donations where amount = 200;
reset role;
select t.is('CF15 nobody can delete anyone else''s pledge', (select count(*) from public.donations where user_id = 'a8000000-0000-0000-0000-000000000001'), 4::bigint);
select t.is('CF16 nobody has the supporter ring before a confirmation', (select count(*) from public.profiles where supporter), 0::bigint);
set role authenticated;

-- nothing counts until the owner confirms
select t.is('CF17 the city board is empty before any confirmation', (select count(*) from public.city_donations), 0::bigint);
select t.is('CF18 so is the wall', (select count(*) from public.donation_wall), 0::bigint);
select t.is('CF19 and the month''s total', (select total || ' ' || coffees from public.coffee_month), '0 0');

reset role;
update public.donations set status = 'confirmed' where amount in (500, 300);
select t.is('CF20 confirming stamps the time; the rest stay pending',
  (select string_agg(amount || ' ' || city || ' ' || status || ' ' || (confirmed_at is not null), ', ' order by amount) from public.donations),
  '200 Lahore pending false, 210 Lahore pending false, 220 Lahore pending false, 300 Karachi confirmed true, 500 Lahore confirmed true');
select t.is('CF21 only a donor who agreed to be named gets the supporter ring',
  (select string_agg(username || ' ' || supporter, ', ' order by username) from public.profiles), 'ali true, cy_x false, sara false');
set role authenticated;
select t.as_user('c8000000-0000-0000-0000-000000000003');
insert into public.donations (amount, method) values (800, 'bank');
reset role;
update public.donations set status = 'confirmed' where amount = 800;
set role authenticated;

select t.is('CF22 the city board counts confirmed pledges and leaves out Other',
  (select string_agg(city || ' ' || total || ' ' || donors, ', ' order by total desc) from public.city_donations), 'Lahore 500 1, Karachi 300 1');
select t.is('CF23 the wall names only donors who agreed',
  (select string_agg(name || ' ' || city || ' ' || amount, ', ' order by amount desc) from public.donation_wall), 'Anonymous Other 800, Ali Khan Lahore 500, Anonymous Karachi 300');
select t.is('CF24 the month''s total counts confirmed pledges', (select total || ' ' || coffees from public.coffee_month), '1600 3');

select t.as_user('a8000000-0000-0000-0000-000000000001');
delete from public.donations where amount = 500;
select t.is('CF25 a confirmed pledge cannot be withdrawn', (select count(*) from public.donations where amount = 500), 1::bigint);
select t.as_user('b8000000-0000-0000-0000-000000000002');
select t.is('CF26 nobody can give themselves the supporter ring', t.err($q$update public.profiles set supporter = true where id = auth.uid()$q$), '42501');

-- signed out
set role anon;
select t.as_user(null);
select t.is('CF27 signed out cannot read the city board', t.err($q$select * from public.city_donations$q$), '42501');
select t.is('CF28 signed out cannot read the wall', t.err($q$select * from public.donation_wall$q$), '42501');
select t.is('CF29 signed out cannot read the month''s total', t.err($q$select * from public.coffee_month$q$), '42501');
select t.is('CF30 signed out cannot pledge', t.err($q$insert into public.donations (amount, method) values (100, 'raast')$q$), '42501');
