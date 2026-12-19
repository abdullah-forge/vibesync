-- Open the library: liked songs, playlists, playlist songs.
\set u random(1, 200)
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-' || lpad(:u::text, 12, '0'), true);
SELECT track FROM public.liked_tracks ORDER BY created_at DESC;
SELECT id, name FROM public.playlists ORDER BY created_at;
SELECT playlist_id, track FROM public.playlist_tracks ORDER BY added_at;
END;
