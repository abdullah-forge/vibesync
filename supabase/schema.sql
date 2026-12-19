-- VibeSync backend, MVP: accounts, cities, battles, votes, friends, chat, donations.
-- Paste this whole file into the Supabase SQL editor and run it once.
--
-- Cities are fixed to the list below. Keep it in step with lib/data/cities.dart.

-- ---------------------------------------------------------------- shared helpers
-- created_at is always the server's clock. A client that sends its own date (to dodge a
-- daily limit or to pin a row to the top) gets now() instead.
create function public.stamp_created_at() returns trigger
language plpgsql as $$
begin
  new.created_at := now();
  return new;
end $$;

-- One side of a battle: {"name", "sub", "style", "pal", "seed"} plus optional "mbid" (MusicBrainz
-- id for the cover), "art" (cover URL from Apple, Audius or Jamendo), "preview" (Apple 30 second
-- preview URL), "itunes" (Apple id), and "src" + "sid" (a full free song on Audius or Jamendo, by
-- id; the app builds the link). Only those keys, only those types, small, and only those hosts,
-- so a row can never break the app for everyone or point people at another site.
create function public.valid_side(s jsonb) returns boolean
language sql immutable as $$
  select jsonb_typeof(s) = 'object'
    and pg_column_size(s) <= 2048
    and not exists (
      select 1 from jsonb_object_keys(s) k
      where k not in ('name', 'sub', 'style', 'pal', 'seed', 'mbid', 'art', 'preview', 'itunes', 'src', 'sid')
    )
    and jsonb_typeof(s -> 'name') = 'string' and char_length(btrim(s ->> 'name')) between 1 and 80
    and coalesce(jsonb_typeof(s -> 'sub'), 'string') = 'string' and char_length(coalesce(s ->> 'sub', '')) <= 80
    and coalesce(jsonb_typeof(s -> 'style'), 'number') = 'number'
    and coalesce(jsonb_typeof(s -> 'pal'), 'number') = 'number'
    and coalesce(jsonb_typeof(s -> 'seed'), 'number') = 'number'
    and coalesce(jsonb_typeof(s -> 'itunes'), 'number') = 'number'
    and (s -> 'mbid' is null or (jsonb_typeof(s -> 'mbid') = 'string' and s ->> 'mbid' ~ '^[0-9a-f-]{36}$'))
    and (s -> 'art' is null or (jsonb_typeof(s -> 'art') = 'string'
         and char_length(s ->> 'art') <= 400 and (
              s ->> 'art' ~ '^https://is[0-9]-ssl\.mzstatic\.com/[A-Za-z0-9/._%+-]+$'
           or s ->> 'art' ~ '^https://creatornode\.audius\.co/content/[A-Za-z0-9]+/(150x150|480x480|1000x1000)\.jpg$'
           or s ->> 'art' ~ '^https://usercontent\.jamendo\.com/\?[A-Za-z0-9=&._%-]+$')))
    and (s -> 'src' is null) = (s -> 'sid' is null)
    and (s -> 'src' is null or (jsonb_typeof(s -> 'src') = 'string' and s ->> 'src' in ('audius', 'jamendo')))
    and (s -> 'sid' is null or (jsonb_typeof(s -> 'sid') = 'string' and s ->> 'sid' ~ '^[A-Za-z0-9]{1,24}$'))
    and (s -> 'preview' is null or (jsonb_typeof(s -> 'preview') = 'string'
         and char_length(s ->> 'preview') <= 400 and s ->> 'preview' ~ '^https://audio-ssl\.itunes\.apple\.com/[A-Za-z0-9/._%+-]+$'));
$$;

-- ---------------------------------------------------------------- profiles
-- One row per account. Created by a trigger when someone signs up.
-- bio is one short line about your taste. avatar is a small JPEG (the app shrinks it to about
-- 200 px, roughly 10 KB) stored as base64 text, so no file storage is needed. avatar_v goes up
-- every time the picture changes, so phones only download a friend's picture when it is new.
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  username text not null unique check (username ~ '^[a-z0-9_.]{3,20}$'),
  city text not null default 'Other'
    check (city in ('Lahore', 'Karachi', 'Islamabad', 'Faisalabad', 'Multan', 'Peshawar', 'Quetta', 'Other')),
  bio text check (bio is null or char_length(bio) <= 80),
  avatar text check (avatar is null or char_length(avatar) <= 40000),
  avatar_v int not null default 0,
  city_changed_at timestamptz,
  supporter boolean not null default false, -- bought a coffee (confirmed) and agreed to be named; set by a trigger
  username_picked boolean not null default false, -- false while the username is one we made up (Google sign-in)
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- You can read your own profile. Other people's profiles open up only once you are
-- connected (a friend request either way), see the "friends" section below. Leaderboards
-- show names through views, which do not need this.
create policy "see own profile" on public.profiles
  for select to authenticated using (id = auth.uid());

-- You can change your own name, city, bio and picture. Not your username, and nothing of anyone else's.
create policy "change own profile" on public.profiles
  for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
revoke update on public.profiles from authenticated;
grant update (name, city, bio, avatar) on public.profiles to authenticated;

create function public.bump_avatar_version() returns trigger
language plpgsql as $$
begin
  if new.avatar is distinct from old.avatar then
    new.avatar_v := old.avatar_v + 1;
  end if;
  return new;
end $$;

create trigger profiles_avatar_version
  before update on public.profiles
  for each row execute function public.bump_avatar_version();

-- City votes and the coffee board count your city at the moment you act, so hopping between
-- cities would let one person vote in every city-only battle. The first change after sign-up
-- is free; after that a city can change once every 30 days.
create function public.guard_city_change() returns trigger
language plpgsql as $$
begin
  if new.city is distinct from old.city then
    if old.city_changed_at is not null and old.city_changed_at > now() - interval '30 days' then
      raise exception 'You can change your city once every 30 days.' using errcode = 'P0001';
    end if;
    new.city_changed_at := now();
  end if;
  return new;
end $$;

create trigger profiles_city_change
  before update on public.profiles
  for each row execute function public.guard_city_change();

create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  picked text := nullif(trim(new.raw_user_meta_data ->> 'city'), '');
  -- Email sign-up sends "name"; Google sends "full_name" (and "name").
  full_name text := left(coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'name'), ''),
    nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''),
    nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
    'Listener'), 40);
  wanted text := lower(nullif(trim(new.raw_user_meta_data ->> 'username'), ''));
  picked_name boolean := true;
  base text;
begin
  -- Use the username they asked for if it is valid and free; otherwise make one up,
  -- and let them swap it once for one they choose (claim_username).
  if wanted is null or wanted !~ '^[a-z0-9_.]{3,20}$'
     or exists (select 1 from public.profiles where username = wanted) then
    picked_name := false;
    base := left(coalesce(nullif(regexp_replace(lower(full_name), '[^a-z0-9]+', '', 'g'), ''), 'user'), 12);
    wanted := base;
    while length(wanted) < 3 or exists (select 1 from public.profiles where username = wanted) loop
      wanted := base || '_' || substr(md5(random()::text || clock_timestamp()::text), 1, 4);
    end loop;
  end if;

  insert into public.profiles (id, name, username, username_picked, city)
  values (
    new.id,
    full_name,
    wanted,
    picked_name,
    case when picked in ('Lahore', 'Karachi', 'Islamabad', 'Faisalabad', 'Multan', 'Peshawar', 'Quetta')
         then picked else 'Other' end
  );
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------- battles
-- a and b describe the two sides; see valid_side above for the exact shape.
-- city is null for a battle everyone votes in, or a city name for a city-only battle:
-- everyone can read the result, only people living in that city can vote.
-- Vote counts live on the row so that everyone can read them without seeing who voted.
create table public.battles (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('album', 'song', 'artist', 'genre')),
  a jsonb not null check (public.valid_side(a)),
  b jsonb not null check (public.valid_side(b)),
  city text check (city in ('Lahore', 'Karachi', 'Islamabad', 'Faisalabad', 'Multan', 'Peshawar', 'Quetta')),
  votes_a integer not null default 0,
  votes_b integer not null default 0,
  ends_at timestamptz not null,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  hidden boolean not null default false, -- set by you, or automatically after 3 reports
  created_at timestamptz not null default now()
);

alter table public.battles enable row level security;

create trigger battles_created_at before insert on public.battles
  for each row execute function public.stamp_created_at();

-- Everyone can read battles, except ones hidden for breaking the rules (their creator still sees them).
create policy "battles are public" on public.battles
  for select to authenticated using (not hidden or created_by = auth.uid());

-- A creator can take back a battle in its first hour (a typo, the wrong song). After that it stays.
create policy "creator deletes a fresh battle" on public.battles
  for delete to authenticated
  using (created_by = auth.uid() and created_at > now() - interval '1 hour');

-- Signed-in users can start a battle that runs up to 8 days. They cannot set the counts,
-- and a city-only battle must be for their own city.
create policy "signed-in users start battles" on public.battles
  for insert to authenticated
  with check (
    created_by = auth.uid()
    and votes_a = 0 and votes_b = 0
    and ends_at > now() and ends_at < now() + interval '8 days'
    and (city is null or city = (select p.city from public.profiles p where p.id = auth.uid()))
    -- at most 10 new battles per person per day, so nobody can bury the list
    and (select count(*) from public.battles b
         where b.created_by = auth.uid() and b.created_at > now() - interval '1 day') < 10
  );

-- ---------------------------------------------------------------- votes
-- One vote per person per battle: the primary key enforces it.
-- city is the voter's city at the time of the vote. A trigger fills it in; clients cannot.
create table public.votes (
  battle_id uuid not null references public.battles (id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  side smallint not null check (side in (0, 1)),
  city text,
  created_at timestamptz not null default now(),
  primary key (battle_id, user_id)
);

alter table public.votes enable row level security;

create trigger votes_created_at before insert on public.votes
  for each row execute function public.stamp_created_at();

-- You can see only your own votes.
create policy "see own votes" on public.votes
  for select to authenticated using (user_id = auth.uid());

-- You can vote as yourself, only while the battle is open, and only in a city-only
-- battle if you live in that city. No updates, no deletes.
create policy "vote while open" on public.votes
  for insert to authenticated
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.battles b
      where b.id = battle_id
        and b.ends_at > now()
        and (b.city is null or b.city = (select p.city from public.profiles p where p.id = auth.uid()))
    )
  );

create function public.stamp_vote_city() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.city := (select p.city from public.profiles p where p.id = new.user_id);
  return new;
end $$;

create trigger before_vote
  before insert on public.votes
  for each row execute function public.stamp_vote_city();

-- ---------------------------------------------------------------- counts per city
-- Totals only. Nobody can read this table directly; battle_city_split below
-- is the only way out, and it hides any city with fewer than 3 votes on a battle.
create table public.battle_city_votes (
  battle_id uuid not null references public.battles (id) on delete cascade,
  city text not null,
  votes_a integer not null default 0,
  votes_b integer not null default 0,
  primary key (battle_id, city)
);

alter table public.battle_city_votes enable row level security;
revoke all on public.battle_city_votes from anon, authenticated;

-- Every vote bumps the public counter on its battle, and the counter for the voter's city.
create function public.count_vote() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.side = 0 then
    update public.battles set votes_a = votes_a + 1 where id = new.battle_id;
  else
    update public.battles set votes_b = votes_b + 1 where id = new.battle_id;
  end if;

  if new.city is not null then
    insert into public.battle_city_votes as c (battle_id, city, votes_a, votes_b)
    values (new.battle_id, new.city, (new.side = 0)::int, (new.side = 1)::int)
    on conflict (battle_id, city) do update
      set votes_a = c.votes_a + excluded.votes_a,
          votes_b = c.votes_b + excluded.votes_b;
  end if;
  return new;
end $$;

create trigger on_vote
  after insert on public.votes
  for each row execute function public.count_vote();

create view public.battle_city_split as
  select battle_id, city, votes_a, votes_b
  from public.battle_city_votes
  where votes_a + votes_b >= 3;

revoke all on public.battle_city_split from anon;
grant select on public.battle_city_split to authenticated;

-- ---------------------------------------------------------------- leaderboards
-- Most active voters in the last 7 days. Shows names and counts, never which side.
create view public.weekly_voters as
  select v.user_id, p.name, count(*)::integer as votes
  from public.votes v
  join public.profiles p on p.id = v.user_id
  where v.created_at > now() - interval '7 days'
  group by v.user_id, p.name
  order by votes desc, p.name
  limit 10;

revoke all on public.weekly_voters from anon;
grant select on public.weekly_voters to authenticated;

-- City war: votes per city in the last 7 days. A city appears once it has 3 votes.
create view public.city_war as
  select v.city, count(*)::integer as votes, count(distinct v.user_id)::integer as voters
  from public.votes v
  where v.city is not null and v.city <> 'Other' and v.created_at > now() - interval '7 days'
  group by v.city
  having count(*) >= 3
  order by votes desc, v.city;

revoke all on public.city_war from anon;
grant select on public.city_war to authenticated;

-- ---------------------------------------------------------------- friends
-- Anyone can send a request to anyone they can find. The other person accepts, declines
-- (deletes it) or blocks. One row per pair, whichever way round it was sent.
create table public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  addressee uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  check (requester <> addressee)
);

create unique index friendships_pair
  on public.friendships (least(requester, addressee), greatest(requester, addressee));

create table public.blocks (
  blocker uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  blocked uuid not null references public.profiles (id) on delete cascade,
  primary key (blocker, blocked)
);

alter table public.friendships enable row level security;

create trigger friendships_created_at before insert on public.friendships
  for each row execute function public.stamp_created_at();
alter table public.blocks enable row level security;

-- Helpers. They run with the table owner's rights so a policy can look at rows
-- the caller is not allowed to read (for example "did they block me?").
create function public.is_blocked_between(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  -- Only answers about the caller's own relations, so nobody can map who blocked whom.
  select auth.uid() in (a, b) and exists (
    select 1 from public.blocks
    where (blocker = a and blocked = b) or (blocker = b and blocked = a)
  );
$$;

create function public.are_friends(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  -- Only answers about the caller's own friendships, so nobody can map the friend graph.
  select auth.uid() in (a, b) and exists (
    select 1 from public.friendships
    where status = 'accepted'
      and ((requester = a and addressee = b) or (requester = b and addressee = a))
  );
$$;

revoke all on function public.is_blocked_between(uuid, uuid) from public, anon;
revoke all on function public.are_friends(uuid, uuid) from public, anon;
grant execute on function public.is_blocked_between(uuid, uuid) to authenticated;
grant execute on function public.are_friends(uuid, uuid) to authenticated;

create policy "see my friendships" on public.friendships
  for select to authenticated
  using (requester = auth.uid() or addressee = auth.uid());

create policy "send a request" on public.friendships
  for insert to authenticated
  with check (
    requester = auth.uid()
    and status = 'pending'
    and not public.is_blocked_between(requester, addressee)
    -- at most 30 requests waiting at once, so nobody can spam the whole user list
    and (select count(*) from public.friendships f
         where f.requester = auth.uid() and f.status = 'pending') < 30
  );

-- Only the person who was asked can accept, and nothing else about the row changes.
create policy "accept a request" on public.friendships
  for update to authenticated
  using (addressee = auth.uid() and status = 'pending')
  with check (addressee = auth.uid() and status = 'accepted');
revoke update on public.friendships from authenticated;
grant update (status) on public.friendships to authenticated;

-- Decline, cancel or unfriend: either side can remove the row.
create policy "remove a friendship" on public.friendships
  for delete to authenticated
  using (requester = auth.uid() or addressee = auth.uid());

create policy "see my blocks" on public.blocks
  for select to authenticated using (blocker = auth.uid());

-- Now that friendships exist: you can read the profile of your friends, and of anyone who has
-- sent you a request (so you know who is asking). Sending a request shows you nothing more than
-- search does: the photo and bio open up only when they accept.
create policy "see connected profiles" on public.profiles
  for select to authenticated
  using (exists (
    select 1 from public.friendships f
    where (f.requester = profiles.id and f.addressee = auth.uid())
       or (f.addressee = profiles.id and f.requester = auth.uid() and f.status = 'accepted')
  ));

-- The requests you sent and are still waiting on, with what search already shows.
create function public.my_sent_requests()
returns table (link_id uuid, id uuid, username text, name text, city text)
language sql stable security definer set search_path = public as $$
  select f.id, p.id, p.username, p.name, p.city
  from public.friendships f join public.profiles p on p.id = f.addressee
  where f.requester = auth.uid() and f.status = 'pending';
$$;

revoke all on function public.my_sent_requests() from public, anon;
grant execute on function public.my_sent_requests() to authenticated;

-- Find people by username or name (starts with). The only way to look at strangers.
-- 30 searches a minute and 500 a day, so nobody can walk the whole member list.
create function public.search_people(q text)
returns table (id uuid, username text, name text, city text)
language plpgsql volatile security definer set search_path = public as $$
begin
  perform public.take_quota(auth.uid(), 'search', 30, 500, 'searches');
  return query
    select p.id, p.username, p.name, p.city
    from public.profiles p
    where length(trim(q)) >= 2
      and p.id <> auth.uid()
      and (starts_with(p.username, lower(trim(q))) or starts_with(lower(p.name), lower(trim(q))))
      and not public.is_blocked_between(p.id, auth.uid())
    order by (p.username = lower(trim(q))) desc, p.name
    limit 20;
end $$;

revoke all on function public.search_people(text) from public, anon;
grant execute on function public.search_people(text) to authenticated;

-- Sign-up asks this first, so a taken username is refused out loud instead of being swapped.
create function public.username_available(u text) returns boolean
language sql stable security definer set search_path = public as $$
  select lower(btrim(u)) ~ '^[a-z0-9_.]{3,20}$'
     and not exists (select 1 from public.profiles where username = lower(btrim(u)));
$$;

revoke all on function public.username_available(text) from public;
grant execute on function public.username_available(text) to anon, authenticated;

-- Someone whose username was made up for them (Google sign-in, or theirs was taken) picks
-- their own, once. Passing the one they already have keeps it. False if invalid or taken.
create function public.claim_username(u text) returns boolean
language plpgsql security definer set search_path = public as $$
declare
  wanted text := lower(btrim(u));
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if wanted is null or wanted !~ '^[a-z0-9_.]{3,20}$' then
    return false;
  end if;
  update public.profiles set username = wanted, username_picked = true
    where id = auth.uid() and not username_picked
      and not exists (select 1 from public.profiles p where p.username = wanted and p.id <> auth.uid());
  return found;
exception when unique_violation then
  return false;
end $$;

revoke all on function public.claim_username(text) from public, anon;
grant execute on function public.claim_username(text) to authenticated;

-- Block someone: ends the friendship, wipes any undelivered messages, stops requests both ways.
create function public.block_user(target uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or target = auth.uid() then
    return;
  end if;
  delete from public.friendships
    where (requester = auth.uid() and addressee = target) or (requester = target and addressee = auth.uid());
  delete from public.messages
    where (sender = auth.uid() and recipient = target) or (sender = target and recipient = auth.uid());
  insert into public.blocks (blocker, blocked) values (auth.uid(), target) on conflict do nothing;
end $$;

revoke all on function public.block_user(uuid) from public, anon;
grant execute on function public.block_user(uuid) to authenticated;

-- Who you have blocked (their profile is otherwise hidden from you), and a way back.
create function public.my_blocked() returns table (id uuid, username text, name text)
language sql stable security definer set search_path = public as $$
  select p.id, p.username, p.name
  from public.blocks b join public.profiles p on p.id = b.blocked
  where b.blocker = auth.uid()
  order by p.name;
$$;

create function public.unblock_user(target uuid) returns void
language sql security definer set search_path = public as $$
  delete from public.blocks where blocker = auth.uid() and blocked = target;
$$;

revoke all on function public.my_blocked() from public, anon;
revoke all on function public.unblock_user(uuid) from public, anon;
grant execute on function public.my_blocked() to authenticated;
grant execute on function public.unblock_user(uuid) to authenticated;

-- How alike two friends vote: of the battles you both voted in, how many went the same way.
-- Only between friends, and it returns counts, never which side anyone picked. It counts only
-- battles that closed before today: otherwise a friend could vote, ask again, and work out your
-- side in that one battle from the change.
create function public.taste_match(friend uuid)
returns table (shared integer, agreed integer)
language sql stable security definer set search_path = public as $$
  select count(*)::integer as shared,
         (count(*) filter (where a.side = b.side))::integer as agreed
  from public.votes a
  join public.votes b on b.battle_id = a.battle_id and b.user_id = friend
  join public.battles x on x.id = a.battle_id and x.ends_at < date_trunc('day', now())
  where a.user_id = auth.uid()
    and public.are_friends(auth.uid(), friend);
$$;

revoke all on function public.taste_match(uuid) from public, anon;
grant execute on function public.taste_match(uuid) to authenticated;

-- ---------------------------------------------------------------- messages
-- A message waits here only until the other phone picks it up. The recipient's app saves it
-- on the phone and then deletes it from here. History lives on the phones, not on the server.
-- Anything still undelivered after 30 days can be cleared with:
--   delete from public.messages where created_at < now() - interval '30 days';
create table public.messages (
  id uuid primary key default gen_random_uuid(),
  sender uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  recipient uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  battle_id uuid references public.battles (id) on delete set null,
  created_at timestamptz not null default now(),
  check (sender <> recipient)
);

create index messages_inbox on public.messages (recipient, created_at);

alter table public.messages enable row level security;

create trigger messages_created_at before insert on public.messages
  for each row execute function public.stamp_created_at();

create policy "read my messages" on public.messages
  for select to authenticated
  using (sender = auth.uid() or recipient = auth.uid());

-- You can message only a friend, never someone who blocked you or whom you blocked.
create policy "message a friend" on public.messages
  for insert to authenticated
  with check (
    sender = auth.uid()
    and public.are_friends(sender, recipient)
    and not public.is_blocked_between(sender, recipient)
  );

-- The recipient clears a message once it is saved on their phone.
create policy "clear delivered messages" on public.messages
  for delete to authenticated
  using (recipient = auth.uid());

-- ---------------------------------------------------------------- donations
-- The app never touches money. A donor pays from their own wallet or bank, then adds a
-- pledge here ("I paid Rs 500 by JazzCash"). It starts as pending and counts for nothing.
-- YOU check your wallet and set status = 'confirmed' in the Table Editor. Only confirmed
-- donations reach the city ranking and the supporters wall. People cannot confirm their own.
create table public.donations (
  id uuid primary key default gen_random_uuid(),
  -- Becomes null if the donor deletes their account: the money was real, so it stays on the board as Anonymous.
  user_id uuid default auth.uid() references public.profiles (id) on delete set null,
  amount integer not null check (amount between 10 and 1000000), -- Pakistani rupees
  city text,                                                      -- the donor's city, stamped by a trigger
  method text not null check (method in ('jazzcash', 'easypaisa', 'raast', 'bank', 'link', 'other')),
  reference text check (reference is null or char_length(reference) <= 40), -- e.g. last digits of the transaction id
  show_name boolean not null default false,                       -- show their name on the wall, or "Anonymous"
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected')),
  created_at timestamptz not null default now(),
  confirmed_at timestamptz
);

alter table public.donations enable row level security;

create trigger donations_created_at before insert on public.donations
  for each row execute function public.stamp_created_at();

create policy "see my donations" on public.donations
  for select to authenticated using (user_id = auth.uid());

-- Up to 5 pledges can wait for confirmation at once, so nobody can flood your table.
create policy "add a pledge" on public.donations
  for insert to authenticated
  with check (
    user_id = auth.uid()
    and status = 'pending'
    and confirmed_at is null
    and (select count(*) from public.donations d where d.user_id = auth.uid() and d.status = 'pending') < 5
  );

-- A mistaken pledge can be withdrawn while it is still pending. Nothing else can be changed.
create policy "withdraw a pending pledge" on public.donations
  for delete to authenticated using (user_id = auth.uid() and status = 'pending');

create function public.stamp_donation() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.city := (select p.city from public.profiles p where p.id = new.user_id);
  elsif new.status = 'confirmed' and old.status <> 'confirmed' then
    new.confirmed_at := now();
    -- A thank-you friends can see: a lime ring on their picture. Only if they agreed to be named.
    if new.show_name and new.user_id is not null then
      update public.profiles set supporter = true where id = new.user_id;
    end if;
  end if;
  return new;
end $$;

create trigger before_donation
  before insert or update on public.donations
  for each row execute function public.stamp_donation();

-- Confirmed donations per city. "Other" is not a city, so it does not compete.
create view public.city_donations as
  select city, sum(amount)::integer as total, count(distinct coalesce(user_id, id))::integer as donors
  from public.donations
  where status = 'confirmed' and city is not null and city <> 'Other'
  group by city
  order by total desc, city;

-- Confirmed donations, biggest first. The name shows only if the donor allowed it.
create view public.donation_wall as
  select d.id,
         case when d.show_name and p.name is not null then p.name else 'Anonymous' end as name,
         d.city, d.amount, d.confirmed_at
  from public.donations d
  left join public.profiles p on p.id = d.user_id
  where d.status = 'confirmed'
  order by d.amount desc, d.confirmed_at
  limit 50;

-- This month's confirmed coffee money, for the monthly goal bar. One number, no names.
create view public.coffee_month as
  select coalesce(sum(amount), 0)::integer as total, count(*)::integer as coffees
  from public.donations
  where status = 'confirmed' and confirmed_at >= date_trunc('month', now());

revoke all on public.coffee_month from anon;
grant select on public.coffee_month to authenticated;

revoke all on public.city_donations from anon;
revoke all on public.donation_wall from anon;
grant select on public.city_donations to authenticated;
grant select on public.donation_wall to authenticated;

-- ---------------------------------------------------------------- reports and moderation
-- Anyone signed in can report a person, a battle or a message. Nobody can read reports through
-- the app; you read them in the Table Editor (see SETUP.md). Messages are deleted from the server
-- once delivered, so a message report carries the text the reporter saw (treat it as their claim).
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter uuid default auth.uid() references public.profiles (id) on delete set null,
  target_kind text not null check (target_kind in ('user', 'battle', 'message')),
  target_id uuid not null,
  reason text not null check (reason in ('spam', 'harassment', 'sexual', 'impersonation', 'other')),
  note text check (note is null or char_length(note) <= 300),
  evidence text check (evidence is null or char_length(evidence) <= 1000),
  status text not null default 'open' check (status in ('open', 'done')),
  created_at timestamptz not null default now(),
  unique (reporter, target_kind, target_id)
);

alter table public.reports enable row level security;

create trigger reports_created_at before insert on public.reports
  for each row execute function public.stamp_created_at();

-- At most 20 reports a day each, so reporting cannot be used to flood your table.
create policy "file a report" on public.reports
  for insert to authenticated
  with check (
    reporter = auth.uid()
    and status = 'open'
  ); -- 20 a day: see limit_reports

-- Three different people reporting a battle hide it at once, before you have even looked.
-- Only accounts older than three days count, so a few fresh throwaway accounts cannot empty the
-- feed, and battles you seeded yourself (no creator) are never hidden automatically.
-- You can bring it back: update public.battles set hidden = false where id = '...';
create function public.hide_reported_battle() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.target_kind = 'battle'
     and exists (select 1 from public.battles b where b.id = new.target_id and b.created_by is not null)
     and (select count(distinct r.reporter)
          from public.reports r join public.profiles p on p.id = r.reporter
          where r.target_kind = 'battle' and r.target_id = new.target_id
            and p.created_at < now() - interval '3 days') >= 3 then
    update public.battles set hidden = true where id = new.target_id;
  end if;
  return new;
end $$;

create trigger after_report
  after insert on public.reports
  for each row execute function public.hide_reported_battle();

-- ---------------------------------------------------------------- indexes
-- Lookups by person. The policies above search these columns on every request, and
-- deleting an account cascades through them, so each gets an index of its own.
create index friendships_requester on public.friendships (requester);
create index friendships_addressee on public.friendships (addressee);
create index votes_user on public.votes (user_id);
create index battles_creator on public.battles (created_by, created_at);
create index battles_open on public.battles (ends_at);
create index messages_sender on public.messages (sender);
create index blocks_blocked on public.blocks (blocked);
create index donations_user on public.donations (user_id, status);
create index reports_target on public.reports (target_kind, target_id);

-- ---------------------------------------------------------------- rate limits
-- Counting rows is not enough where rows can be deleted: delivered messages are cleared,
-- declined requests vanish, a fresh battle or a pending coffee can be withdrawn. So every
-- such action also leaves a line here, kept for a day, and the limits count these lines.
-- Nobody can read or write this table from the app; only the triggers below touch it.
create table public.action_log (
  who uuid not null references auth.users (id) on delete cascade,
  kind text not null,
  at timestamptz not null default now()
);

create index action_log_who on public.action_log (who, kind, at);

alter table public.action_log enable row level security;
revoke all on public.action_log from anon, authenticated;

create function public.take_quota(p_who uuid, p_kind text, per_minute int, per_day int, what text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_who is null then
    return;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_who::text || ':' || p_kind, 0));
  delete from public.action_log where who = p_who and kind = p_kind and at < now() - interval '1 day';
  if per_minute is not null and (select count(*) from public.action_log
      where who = p_who and kind = p_kind and at > now() - interval '1 minute') >= per_minute then
    raise exception 'Slow down: at most % % a minute.', per_minute, what using errcode = 'P0001';
  end if;
  if (select count(*) from public.action_log where who = p_who and kind = p_kind) >= per_day then
    raise exception 'That is % % today, the most there is room for. Try again tomorrow.', per_day, what
      using errcode = 'P0001';
  end if;
  insert into public.action_log (who, kind) values (p_who, p_kind);
end $$;

-- Only the triggers call it; the app cannot, or it could use up someone else's allowance.
revoke all on function public.take_quota(uuid, text, int, int, text) from public, anon, authenticated;

create function public.limit_messages() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.take_quota(new.sender, 'message', 30, 1000, 'messages');
  return new;
end $$;

create function public.limit_friend_requests() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.take_quota(new.requester, 'friend_request', 10, 50, 'friend requests');
  return new;
end $$;

create function public.limit_battles() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.take_quota(new.created_by, 'battle', 5, 10, 'new battles');
  return new;
end $$;

create function public.limit_pledges() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.take_quota(new.user_id, 'pledge', 5, 20, 'coffee pledges');
  return new;
end $$;

create function public.limit_reports() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.take_quota(new.reporter, 'report', 5, 20, 'reports');
  return new;
end $$;

-- Every new picture makes each friend's phone download it once, so changes are limited.
create function public.limit_avatar() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.avatar is distinct from old.avatar then
    perform public.take_quota(new.id, 'avatar', 2, 10, 'picture changes');
  end if;
  return new;
end $$;

revoke all on function public.limit_reports() from public, anon, authenticated;
revoke all on function public.limit_avatar() from public, anon, authenticated;
revoke all on function public.limit_messages() from public, anon, authenticated;
revoke all on function public.limit_friend_requests() from public, anon, authenticated;
revoke all on function public.limit_battles() from public, anon, authenticated;
revoke all on function public.limit_pledges() from public, anon, authenticated;

create trigger messages_limit before insert on public.messages
  for each row execute function public.limit_messages();
create trigger friendships_limit before insert on public.friendships
  for each row execute function public.limit_friend_requests();
create trigger battles_limit before insert on public.battles
  for each row execute function public.limit_battles();
create trigger donations_limit before insert on public.donations
  for each row execute function public.limit_pledges();
create trigger reports_limit before insert on public.reports
  for each row execute function public.limit_reports();
create trigger profiles_avatar_limit before update of avatar on public.profiles
  for each row execute function public.limit_avatar();

-- ---------------------------------------------------------------- library
-- Songs you liked and playlists you made. Private: only you can see or change them.
-- A song is stored as a battle side (see valid_side) that can be played: a full free song or an
-- Apple preview. key names the song so it is saved once: 'audius:<id>', 'itunes:<id>' or the
-- preview link. The app works it out the same way (songKey in lib/data/library.dart).
create function public.track_key(t jsonb) returns text
language sql immutable as $$
  select coalesce((t ->> 'src') || ':' || (t ->> 'sid'), 'itunes:' || (t ->> 'itunes'), t ->> 'preview');
$$;

create function public.valid_track(t jsonb) returns boolean
language sql immutable as $$
  select public.valid_side(t) and (t ? 'src' or t ? 'preview') and pg_column_size(t) <= 1024;
$$;

create table public.liked_tracks (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  key text not null,
  track jsonb not null check (public.valid_track(track)),
  created_at timestamptz not null default now(),
  primary key (user_id, key),
  check (key = public.track_key(track))
);

alter table public.liked_tracks enable row level security;
revoke all on public.liked_tracks from anon;
revoke update on public.liked_tracks from authenticated;

create policy "see my likes" on public.liked_tracks
  for select to authenticated using (user_id = auth.uid());

-- At most 2,000 liked songs each.
create policy "like a song" on public.liked_tracks
  for insert to authenticated
  with check (
    user_id = auth.uid()
  ); -- at most 2,000: see cap_library below

create policy "unlike a song" on public.liked_tracks
  for delete to authenticated using (user_id = auth.uid());

create table public.playlists (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  created_at timestamptz not null default now()
);

create index playlists_owner on public.playlists (owner, created_at);

alter table public.playlists enable row level security;
revoke all on public.playlists from anon;
revoke update on public.playlists from authenticated;
grant update (name) on public.playlists to authenticated;

create policy "see my playlists" on public.playlists
  for select to authenticated using (owner = auth.uid());

-- At most 50 playlists each.
create policy "make a playlist" on public.playlists
  for insert to authenticated
  with check (
    owner = auth.uid()
  ); -- at most 50: see cap_library below

create policy "rename my playlist" on public.playlists
  for update to authenticated using (owner = auth.uid()) with check (owner = auth.uid());

create policy "delete my playlist" on public.playlists
  for delete to authenticated using (owner = auth.uid());

create table public.playlist_tracks (
  playlist_id uuid not null references public.playlists (id) on delete cascade,
  key text not null,
  track jsonb not null check (public.valid_track(track)),
  added_at timestamptz not null default now(),
  primary key (playlist_id, key),
  check (key = public.track_key(track))
);

create index playlist_tracks_order on public.playlist_tracks (playlist_id, added_at);

alter table public.playlist_tracks enable row level security;
revoke all on public.playlist_tracks from anon;
revoke update on public.playlist_tracks from authenticated;

create function public.owns_playlist(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.playlists where id = p and owner = auth.uid());
$$;

revoke all on function public.owns_playlist(uuid) from public, anon;
grant execute on function public.owns_playlist(uuid) to authenticated;

create policy "see songs in my playlists" on public.playlist_tracks
  for select to authenticated using (public.owns_playlist(playlist_id));

create policy "add a song to my playlist" on public.playlist_tracks
  for insert to authenticated
  with check (public.owns_playlist(playlist_id)); -- limits: see cap_library below

create policy "remove a song from my playlist" on public.playlist_tracks
  for delete to authenticated using (public.owns_playlist(playlist_id));

-- The library limits: 2,000 liked songs, 50 playlists, 500 songs a playlist and 2,000 playlist
-- songs in all, so one account can never fill the free plan's 500 MB. A trigger, not the
-- policies above: a policy cannot see the other rows of a many-row insert, and the lock makes
-- one person's parallel requests count one after another.
create function public.cap_library() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  who uuid;
begin
  if tg_table_name = 'liked_tracks' then
    perform pg_advisory_xact_lock(hashtextextended('likes:' || new.user_id, 0));
    if (select count(*) from public.liked_tracks where user_id = new.user_id) >= 2000 then
      raise exception 'You can like up to 2,000 songs.' using errcode = '42501';
    end if;
  elsif tg_table_name = 'playlists' then
    perform pg_advisory_xact_lock(hashtextextended('playlists:' || new.owner, 0));
    if (select count(*) from public.playlists where owner = new.owner) >= 50 then
      raise exception 'You can have up to 50 playlists.' using errcode = '42501';
    end if;
  else
    select owner into who from public.playlists where id = new.playlist_id;
    perform pg_advisory_xact_lock(hashtextextended('playlists:' || who, 0));
    if (select count(*) from public.playlist_tracks where playlist_id = new.playlist_id) >= 500 then
      raise exception 'A playlist holds up to 500 songs.' using errcode = '42501';
    end if;
    if (select count(*) from public.playlist_tracks t join public.playlists l on l.id = t.playlist_id
        where l.owner = who) >= 2000 then
      raise exception 'Your playlists hold up to 2,000 songs in all.' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;

revoke all on function public.cap_library() from public, anon, authenticated;

create trigger liked_tracks_cap before insert on public.liked_tracks
  for each row execute function public.cap_library();
create trigger playlists_cap before insert on public.playlists
  for each row execute function public.cap_library();
create trigger playlist_tracks_cap before insert on public.playlist_tracks
  for each row execute function public.cap_library();

-- Delete my account. Removes the login, profile, friends, blocks, waiting messages and own votes.
-- Battles you started stay (without your name). Vote totals keep their numbers but nothing links
-- them to you. Confirmed coffees stay on the board as Anonymous; pledges never confirmed are
-- deleted. Reports you filed stay (without your name) so moderation still works, and the
-- notes on closed ones are cleared.
create function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  delete from public.donations where user_id = auth.uid() and status <> 'confirmed';
  update public.reports set note = null, evidence = null where reporter = auth.uid() and status = 'done';
  delete from auth.users where id = auth.uid();
end $$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- ---------------------------------------------------------------- realtime
-- Only an open chat listens live (new messages for you). Battles and friend lists are fetched
-- instead: live vote counts would push every vote to every open phone, and the free plan
-- allows 200 live connections and 2 million live messages a month.
alter publication supabase_realtime add table public.messages;

-- ---------------------------------------------------------------- push notifications
-- A phone that switched notifications on leaves its Firebase address (a "token") here. The table
-- is closed to the app: phones go through register_device and unregister_device, and a push
-- is sent by a trigger, never by a client. Nothing here holds a message or a name: the trigger
-- passes only the token and the kind, so Google never sees what was said or who said it.
create table public.device_tokens (
  token text primary key check (char_length(token) between 20 and 4096),
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index device_tokens_user on public.device_tokens (user_id, created_at desc);
alter table public.device_tokens enable row level security;
revoke all on public.device_tokens from anon, authenticated;

-- Where the Edge Function lives and the secret it expects. Filled in once by the owner (SETUP.md,
-- section 7). Closed to the app. With no row here, pushes are simply off.
create table public.push_settings (
  only_row boolean primary key default true check (only_row),
  url text not null check (url like 'https://%'),
  secret text not null check (char_length(secret) >= 24)
);
alter table public.push_settings enable row level security;
revoke all on public.push_settings from anon, authenticated;

create function public.register_device(p_token text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  if p_token is null or char_length(p_token) not between 20 and 4096 then
    raise exception 'That is not a device token' using errcode = '22023';
  end if;
  perform public.take_quota(auth.uid(), 'register_device', 10, 40, 'notification setups');
  -- A phone changes hands when someone else signs in on it.
  insert into public.device_tokens (token, user_id) values (p_token, auth.uid())
  on conflict (token) do update set user_id = excluded.user_id, created_at = now();
  -- Keep the newest five phones per account.
  delete from public.device_tokens
  where user_id = auth.uid()
    and token not in (select token from public.device_tokens where user_id = auth.uid()
                      order by created_at desc limit 5);
end $$;

create function public.unregister_device(p_token text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  delete from public.device_tokens where token = p_token and user_id = auth.uid();
end $$;

revoke all on function public.register_device(text), public.unregister_device(text) from public, anon;
grant execute on function public.register_device(text), public.unregister_device(text) to authenticated;

-- Asks the Edge Function (through pg_net, which sends the request in the background) to push to
-- these phones. A problem here must never stop a message or a request from going through.
create function public.send_push(p_user uuid, p_kind text) returns void
language plpgsql security definer set search_path = public as $$
declare
  cfg public.push_settings;
  tokens text[];
begin
  select * into cfg from public.push_settings;
  if not found then
    return;
  end if;
  select array_agg(token) into tokens from public.device_tokens where user_id = p_user;
  if tokens is null then
    return;
  end if;
  perform net.http_post(
    url := cfg.url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', cfg.secret),
    body := jsonb_build_object('tokens', to_jsonb(tokens), 'kind', p_kind)
  );
exception when others then
  null;
end $$;
revoke all on function public.send_push(uuid, text) from public, anon, authenticated;

create function public.push_new_message() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.send_push(new.recipient, 'message');
  return new;
end $$;

create function public.push_new_request() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'pending' then
    perform public.send_push(new.addressee, 'request');
  end if;
  return new;
end $$;

create trigger messages_push after insert on public.messages
  for each row execute function public.push_new_message();
create trigger friendships_push after insert on public.friendships
  for each row execute function public.push_new_request();

-- pg_net sends the request. Hosted Supabase has it; a plain Postgres does not, and then pushes
-- stay off (send_push swallows the error).
do $$ begin
  create extension if not exists pg_net;
exception when others then
  raise notice 'pg_net is not available here: pushes stay off';
end $$;

-- ---------------------------------------------------------------- signed-out callers
-- The publishable key ships inside the app, so anyone can call the API without an account.
-- The app shows nothing before sign-in, so signed-out callers get no table or view at all;
-- username_available (granted above) is the one thing the sign-up form needs.
revoke all on all tables in schema public from anon;
