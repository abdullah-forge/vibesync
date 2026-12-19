-- Open Friends: my links with names.
\set u random(1, 200)
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-' || lpad(:u::text, 12, '0'), true);
SELECT f.id, f.status, p.username, p.name, p.city FROM public.friendships f JOIN public.profiles p ON p.id = CASE WHEN f.requester = auth.uid() THEN f.addressee ELSE f.requester END WHERE f.requester = auth.uid() OR f.addressee = auth.uid();
END;
