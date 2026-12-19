-- Pick up my messages, then clear the delivered ones from the server.
\set u random(1, 200)
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-' || lpad(:u::text, 12, '0'), true);
SELECT id, sender, body, created_at FROM public.messages WHERE recipient = auth.uid() ORDER BY created_at;
DELETE FROM public.messages WHERE recipient = auth.uid() AND created_at <= now();
END;
