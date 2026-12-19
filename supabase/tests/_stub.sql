-- Stand-ins for what Supabase provides, so schema.sql loads into a plain Postgres 16.
-- Used only by the test suites in this folder.
\set ON_ERROR_STOP off
\set QUIET on
\set VERBOSITY terse
set client_min_messages = notice;
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if;
end $$;
create schema auth;
create table auth.users (id uuid primary key default gen_random_uuid(), email text, raw_user_meta_data jsonb not null default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
create publication supabase_realtime;
-- pg_net stand-in: remembers each request so the suites can look at what would have been sent.
create schema net;
create table net.calls (id bigserial primary key, url text, headers jsonb, body jsonb);
create function net.http_post(url text, body jsonb default '{}', params jsonb default '{}',
    headers jsonb default '{}', timeout_milliseconds int default 5000) returns bigint
language sql as $$ insert into net.calls (url, headers, body) values (url, headers, body) returning id $$;
grant usage on schema public, auth to anon, authenticated;
alter default privileges in schema public grant all on tables to anon, authenticated;
alter default privileges in schema public grant execute on functions to anon, authenticated, public;

-- Test helpers. t.err runs one statement and returns its error code, or 'ok'.
-- t.is prints PASS or FAIL; the runner counts them.
create schema t;
grant usage on schema t to public;
create function t.err(q text) returns text language plpgsql as $$
begin
  execute q;
  return 'ok';
exception when others then
  return sqlstate;
end $$;
create function t.is(name text, got anyelement, want anyelement) returns void language plpgsql as $$
begin
  if got is not distinct from want then
    raise notice 'PASS %', name;
  else
    raise notice 'FAIL % (got %, want %)', name, got, want;
  end if;
end $$;
grant execute on all functions in schema t to public;

-- Signs in as a user id (or as nobody, with null).
create function t.as_user(id uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(id::text, ''), false);
$$;
grant execute on function t.as_user(uuid) to public;
