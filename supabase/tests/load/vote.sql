-- Vote. Most votes go to a few popular battles, like the battle of the day.
\set b random_zipfian(1, 300, 1.1)
\set side random(0, 1)
\set u random(1, 200)
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-' || lpad(:u::text, 12, '0'), true);
INSERT INTO public.votes (battle_id, side) VALUES (('b0000000-0000-0000-0000-' || lpad(:b::text, 12, '0'))::uuid, :side) ON CONFLICT DO NOTHING;
END;
