-- Load test data: 200 people, 300 open battles, each person friends with 5 others.
-- Loaded into a throwaway database by run.py; never run this against the real project.
\set ON_ERROR_STOP on
\ir ../_stub.sql
\ir ../../schema.sql

insert into auth.users (id, email, raw_user_meta_data)
select ('00000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid,
       'user' || i || '@example.com',
       jsonb_build_object('name', 'User ' || i, 'username', 'user' || i,
                          'city', (array['Lahore','Karachi','Islamabad','Multan'])[1 + i % 4])
from generate_series(1, 200) i;

insert into public.battles (id, kind, a, b, ends_at)
select ('b0000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid, 'album',
       jsonb_build_object('name', 'Album A' || n, 'sub', 'Artist'),
       jsonb_build_object('name', 'Album B' || n, 'sub', 'Artist'),
       now() + interval '3 days'
from generate_series(1, 300) n;

insert into public.friendships (requester, addressee, status)
select ('00000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid,
       ('00000000-0000-0000-0000-' || lpad((((i - 1 + k) % 200) + 1)::text, 12, '0'))::uuid,
       'accepted'
from generate_series(1, 200) i, generate_series(1, 5) k;

-- Flat out, a simulated person can pass the real 30-messages-a-minute limit. pgbench stops a client on
-- any error, so sends go through this helper: it runs the same insert as the signed-in person and counts a
-- "Slow down" refusal instead of failing. Test database only.
create schema load;
create table load.refused (at timestamptz not null default now());
create function load.send(recipient uuid) returns void
language plpgsql security invoker as $$
begin
  insert into public.messages (recipient, body) values (recipient, 'load test message');
exception when sqlstate 'P0001' then
  insert into load.refused default values;
end $$;
grant usage on schema load to authenticated;
grant insert on load.refused to authenticated;
grant execute on function load.send(uuid) to authenticated;

delete from public.action_log;
analyze;
