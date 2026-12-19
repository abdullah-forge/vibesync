-- Open Home: the battle feed and my votes on it.
\set u random(1, 200)
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-' || lpad(:u::text, 12, '0'), true);
SELECT id, kind, a, b, votes_a, votes_b, ends_at, created_by, city, created_at FROM public.battles WHERE ends_at >= now() - interval '7 days' ORDER BY created_at DESC LIMIT 100;
SELECT battle_id, side FROM public.votes WHERE battle_id IN (SELECT id FROM public.battles WHERE ends_at >= now() - interval '7 days' ORDER BY created_at DESC LIMIT 100);
END;
