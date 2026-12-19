// Sends the push notifications the database asks for.
//
// The database calls this (through pg_net, see send_push in schema.sql) when a message or a friend
// request arrives for someone who switched notifications on. It receives phone tokens and a kind
// ("message" or "request"): no names and no message text, so Google never sees either. The text
// of the ping is fixed below.
//
// Secrets (Supabase dashboard, Edge Functions, Secrets):
//   FIREBASE_SERVICE_ACCOUNT  the service-account JSON from Firebase, pasted as one value
//   PUSH_SECRET               a random string, the same one stored in push_settings.secret
// Deploy with "Verify JWT" turned off: the database has no user token to send, so the shared
// secret above is what keeps strangers out.
import { JWT } from 'npm:google-auth-library@9'

const SECRET = Deno.env.get('PUSH_SECRET') ?? ''
const ACCOUNT = JSON.parse(Deno.env.get('FIREBASE_SERVICE_ACCOUNT') ?? '{}')

const TEXT: Record<string, string> = {
  message: 'You have a new message.',
  request: 'Someone sent you a friend request.',
}

// A real person has a handful of phones; more than this is not a real request.
const MOST_TOKENS = 10

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('Method not allowed', { status: 405 })
  if (SECRET.length < 24 || req.headers.get('x-push-secret') !== SECRET) {
    return new Response('Not allowed', { status: 401 })
  }
  if (!ACCOUNT.client_email || !ACCOUNT.private_key || !ACCOUNT.project_id) {
    return new Response('Firebase is not set up', { status: 500 })
  }

  let tokens: unknown, kind: unknown
  try {
    ;({ tokens, kind } = await req.json())
  } catch {
    return new Response('Bad request', { status: 400 })
  }
  if (typeof kind !== 'string' || !(kind in TEXT)) return new Response('Bad request', { status: 400 })
  if (!Array.isArray(tokens) || tokens.length === 0 || tokens.length > MOST_TOKENS ||
      !tokens.every((t) => typeof t === 'string' && t.length >= 20 && t.length <= 4096)) {
    return new Response('Bad request', { status: 400 })
  }

  const auth = new JWT({
    email: ACCOUNT.client_email,
    key: ACCOUNT.private_key,
    scopes: ['https://www.googleapis.com/auth/firebase.messaging'],
  })
  const { token: access } = await auth.getAccessToken()
  if (!access) return new Response('Could not sign in to Firebase', { status: 502 })

  const url = `https://fcm.googleapis.com/v1/projects/${ACCOUNT.project_id}/messages:send`
  const results = await Promise.all((tokens as string[]).map(async (token) => {
    const res = await fetch(url, {
      method: 'POST',
      headers: { Authorization: `Bearer ${access}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: 'VibeSync', body: TEXT[kind as string] },
          data: { kind: kind as string },
          android: { priority: 'HIGH' },
        },
      }),
    })
    // Firebase's reason goes to the function log (never a token or a name), so a wrong key or a
    // wrong project shows up there instead of as a silent "sent: 0".
    if (res.status !== 200) console.error('FCM', res.status, (await res.text()).slice(0, 300))
    return res.status
  }))
  // 404 means Firebase no longer knows that phone (the app was removed). The database keeps at
  // most five phones per account and replaces them as people sign in, so these clear themselves.
  return Response.json({ sent: results.filter((s) => s === 200).length, total: results.length, statuses: results })
})
