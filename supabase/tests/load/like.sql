-- Like or unlike one of 60 songs.
\set s random(1, 60)
\set like random(0, 2)
\set u random(1, 200)
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-' || lpad(:u::text, 12, '0'), true);
\if :like > 0
INSERT INTO public.liked_tracks (key, track) VALUES ('audius:t' || :s, jsonb_build_object('name', 'Song ' || :s, 'sub', 'Artist', 'src', 'audius', 'sid', 't' || :s)) ON CONFLICT DO NOTHING;
\else
DELETE FROM public.liked_tracks WHERE key = 'audius:t' || :s;
\endif
END;
