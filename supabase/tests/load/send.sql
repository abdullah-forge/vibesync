-- Send a chat message to one of my 5 friends.
\set k random(1, 5)
\set u random(1, 200)
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-' || lpad(:u::text, 12, '0'), true);
\set r ((:u - 1 + :k) % 200) + 1
SELECT load.send(('00000000-0000-0000-0000-' || lpad(:r::text, 12, '0'))::uuid);
END;
