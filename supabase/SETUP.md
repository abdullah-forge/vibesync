# Supabase setup (about 10 minutes)

You do this once. After it, the app runs against real accounts and shared votes.

## 1. Create the project

1. Sign in at supabase.com and click **New project**. The free plan is enough.
2. Pick a name (`vibesync`), a database password you will not need again, and the region closest to your users.
3. Wait until the project says it is ready.

## 2. Create the tables

1. Open **SQL Editor** in the left menu and click **New query**.
2. Paste the whole of `supabase/schema.sql` and press **Run**.
3. New query again. Paste `supabase/seed.sql` and run it. That adds five starter battles with zero votes.

`schema.sql` also switches on the security rules (row level security). Do not turn those off.

## 3. Sign-in: email, Google, and the emails it sends

All free. Do 3a and 3b; 3c and 3d can wait, but read what happens without them.

### 3a. Email and password

Open **Authentication, then Sign In / Providers, then Email**:

- **Enable email provider**: on.
- **Confirm email**: on, once 3c is done. Until then leave it off (see 3c for why).
- **Minimum password length**: `8`. The app asks for the same and also refuses common passwords
  (`lib/features/auth/password_rules.dart`).
- **Secure email change**: on.

### 3b. Where sign-in links come back to

Open **Authentication, then URL Configuration**:

- **Site URL**: your `APP_URL` (the web link), for example `https://vibesync.pages.dev`.
- **Redirect URLs**, add both:
  - `https://vibesync.pages.dev/**` (your `APP_URL` followed by `/**`)
  - `com.vibesync.vibesync://login-callback` (the Android app; it is registered in `AndroidManifest.xml`)

Email confirmation, password reset and Google sign-in all send people back to one of these.

### 3c. Real emails through Brevo (free, 300 a day)

Supabase's own mail server only writes to the project's team members, a couple of times an hour. Real users would
never get the confirm or reset email. So:

1. Make a free account at brevo.com. Under **Senders, Domains and Dedicated IPs** add and verify the address the
   emails come from (your Gmail works).
2. **SMTP and API, then SMTP**: note the **SMTP server** (`smtp-relay.brevo.com`), **port** `587` and **login**, and
   click **Generate a new SMTP key**. Copy the key; Brevo shows it once.
3. In Supabase open **Authentication, then Emails, then SMTP Settings**, switch on **Enable custom SMTP** and fill in:
   sender email (the verified one), sender name `VibeSync`, host `smtp-relay.brevo.com`, port `587`,
   username (the Brevo login), password (the SMTP key).
4. **Authentication, then Rate Limits**: set **emails sent per hour** to `100`. Also set **sign-ups and
   sign-ins** and **token verifications** to `100` per 5 minutes (the default 30 is per IP address, and a
   whole class on one wifi shares one).
5. Now turn **Confirm email** on (3a).

Without this step keep **Confirm email** off. People can still sign up, but **Forgot password?** cannot send anything,
so someone who forgets has to make a new account.

The SMTP key is a password: it goes only into the Supabase dashboard, never into `env.json` or the app.

### 3d. Continue with Google

1. Open console.cloud.google.com, create a project called `VibeSync`.
2. **APIs and Services, then OAuth consent screen**: External; app name `VibeSync`; your email as support and
   developer contact. Scopes: only the default `email`, `profile`, `openid`. Then **Publish app**. With only these
   scopes Google does not need to review it; while it stays in **Testing**, only test users you list can sign in.
3. **Credentials, then Create credentials, then OAuth client ID**, type **Web application**:
   - **Authorized JavaScript origins**: your `APP_URL`.
   - **Authorized redirect URIs**: `https://YOUR-PROJECT.supabase.co/auth/v1/callback` (your Project URL plus
     `/auth/v1/callback`).
4. Copy the **Client ID** and **Client secret** into Supabase: **Authentication, then Sign In / Providers, then
   Google**, switch it on, paste both, save.

Google gives a name and email but no username or city. The first time someone signs in with Google, the app asks
for both before they can vote (`FinishSetupScreen`). Until Google is switched on, the button says so and email
still works.

## 4. Copy two values

Open **Project Settings, then API** (or **Data API** in newer dashboards) and copy:

- **Project URL**, for example `https://abcdxyz.supabase.co`
- **Publishable key** (starts with `sb_publishable_`). Older projects call it the **anon public key** and show a long
  text starting with `eyJ`; that works too. Either one is meant to be public and ships inside the app.

Never copy the **service_role** key anywhere. It bypasses every security rule.

## 5. Give them to the app

Copy `env.example.json` to `env.json` (git ignores it) and fill it in:

```json
{
  "SUPABASE_URL": "https://abcdxyz.supabase.co",
  "SUPABASE_KEY": "sb_publishable_...",
  "APP_URL": "https://your-web-link.example"
}
```

`APP_URL` is where the web build will be hosted. Leave it empty until you have the link.

The `DONATE_*` keys feed the **Buy me a coffee** button (Home and You). All are optional; fill only what you have:

- `COFFEE_PRICE`: what one cup costs in rupees (default 249). It sets the 1, 2 and 3 cup quick picks; **Custom** takes any amount.
- `COFFEE_GOAL` and `COFFEE_GOAL_FOR` (optional): a monthly goal in cups and what it pays for, for example `30`
  and `the domain and the server`. A bar on the coffee card and sheet then shows "This month: 7 of 30 cups"
  from confirmed coffees only. Leave `COFFEE_GOAL` at 0 for no goal; never put a made-up target here.

- `DONATE_LINK`: a payment page you made elsewhere. Opens in the browser, the donor types any amount.
- `DONATE_NAME`: the name on your account, so people can check they are paying the right person.
- `DONATE_JAZZCASH`, `DONATE_EASYPAISA`, `DONATE_RAAST`, `DONATE_BANK`: your number, Raast ID or IBAN.
  People tap a line to copy it and pay from their own app. No fees, any amount.

The app never handles money. In a live build the coffee button stays hidden until you add at least one of these.

Run or build with the file:

```powershell
flutter run -d chrome --dart-define-from-file=env.json
flutter build web --release --csp --no-web-resources-cdn --dart-define-from-file=env.json
flutter build apk --release --split-per-abi --dart-define-from-file=env.json
```

Without `env.json` the app still starts, in **demo mode** with sample data and no login.

## 6. Put it online for free (Cloudflare Pages)

The web build, both Android files and the install page go to one free Cloudflare Pages site.
Pages has no traffic limit; each file must stay under 25 MB, which is why the APK is split by phone type.

1. Build both, as above. `--csp --no-web-resources-cdn` matters: the security headers in `web/_headers`
   allow scripts only from your own site, and these flags make the build need nothing else.
2. Copy the Android files into the web build, with the names the install page links to:
   ```powershell
   Copy-Item build\app\outputs\flutter-apk\app-arm64-v8a-release.apk build\web\VibeSync.apk
   Copy-Item build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk build\web\VibeSync-older-phones.apk
   ```
3. dash.cloudflare.com, then Workers & Pages, Create, Pages, **Upload assets**. Name the project (the name
   becomes `NAME.pages.dev`) and drop the whole `build\web` folder. Later versions: open the project and
   choose Create deployment.
4. Put `https://NAME.pages.dev` into `APP_URL` in `env.json` and into Supabase (section 3b), then build and
   upload once more so sign-in links come back to the right place.
5. Share `https://NAME.pages.dev/get/`. Android people download the APK there; iPhone people get the steps to
   add VibeSync to the Home Screen (iPhones cannot install an APK, and the App Store needs a Mac and $99 a year).

**Android signing key.** Release APKs are signed with `D:\vibesync-keys\vibesync-upload.jks`, read through
`android\key.properties` (both kept out of git). Back up the `D:\vibesync-keys` folder somewhere safe, such
as a USB stick: a new version installs over the old one only when it is signed with the same key. Lose it and
everyone has to uninstall and install again, losing what was only on their phone (chats). Without
`key.properties` a release build stops with an error instead of quietly using the debug key; for a throwaway
test build only, add `-PallowDebugSigning`.

## 7. Notifications when the app is closed (Firebase, free)

Without this the app still works; people just see new messages when they open it. With it, the Android
app gets a ping for a new message or friend request. The ping says only "You have a new message" or
"Someone sent you a friend request": no name and no text, so Google never sees either. iPhone is not
covered (Apple's push service needs a $99-a-year developer account).

The pieces: the phone leaves its Firebase address (`device_tokens`), a database trigger notices a new
message or request and calls an Edge Function (`supabase/functions/push`), and the function asks Firebase
to ping the phone. Until you finish the steps below, nothing is sent and the **Notifications** switch in
You stays hidden.

1. **Firebase project.** console.firebase.google.com, Add project (any name, switch Analytics off). Then
   Add app, Android, package name `com.vibesync.vibesync`. Download `google-services.json` and put it in
   `android\app\`. It holds public settings, not secrets. Rebuild the APK: the build picks the file up by
   itself, and without it the build is exactly as before.
2. **Service-account key (a secret).** Firebase, Project settings, Service accounts, Generate new private
   key. Keep the file out of the project and out of git. You will paste its contents once, in step 4.
3. **Make a shared secret.** Any random string of 24 or more characters. In PowerShell:
   ```powershell
   -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 40 | ForEach-Object { [char]$_ })
   ```
4. **Deploy the function.** Supabase dashboard, Edge Functions, Deploy a new function, Via Editor. Name it
   `push`, paste `supabase/functions/push/index.ts`, and **turn off "Verify JWT"** (the database has no
   user token to send; the shared secret protects it). Then Edge Functions, Secrets, add two:
   `FIREBASE_SERVICE_ACCOUNT` (the whole key file's text) and `PUSH_SECRET` (the string from step 3).
5. **Tell the database where it is.** SQL Editor, one run (use your own address and the same secret):
   ```sql
   insert into public.push_settings (url, secret)
   values ('https://YOUR-PROJECT-REF.supabase.co/functions/v1/push', 'THE-SAME-SECRET');
   ```
   If you run schema.sql again on an existing project, the new push tables and triggers are in it; they do
   nothing until this row exists. To pause pushes later: `delete from public.push_settings;`.
6. **Try it.** Install the new APK, sign in, open You, switch **Notifications** on and allow it. Ask a
   friend (or a second account) to send you a message with VibeSync closed.

**Check it without a phone.** In the SQL Editor, one run makes the database call the function with a made-up
token, then read the answer a few seconds later:
```sql
select net.http_post(url := url, headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret),
  body := jsonb_build_object('tokens', jsonb_build_array('fake-token-for-a-test-0000000001'), 'kind', 'message'))
from public.push_settings;
select id, status_code, left(content, 200) as answer from net._http_response order by id desc limit 3;
```
`{"sent":0,"total":1,"statuses":[400]}` is the good answer: your database reached the function, the function
signed in to Firebase, and Firebase refused only the made-up token. `401` or `403` in `statuses` means
Firebase did not accept the key (check `FIREBASE_SERVICE_ACCOUNT`); `Not allowed` means the two secrets differ.
Pasting into the dashboard's code editor can fail silently, and after "Deploy updates" a second "Deploy updates"
button in a confirmation box must be pressed too; call the function without the secret to see which code is live
(`Not allowed` is ours; a message about "publishable" or "secret" keys is Supabase's template).

If nothing arrives: Edge Functions, `push`, Logs. `401` means the two secrets differ; `500` means
`FIREBASE_SERVICE_ACCOUNT` is missing or not the full JSON. pg_net must be on (Database, Extensions).
Phones that uninstalled the app keep a dead address until five newer ones replace it; that is harmless.

## Cities

People pick a city when they sign up (Lahore, Karachi, Islamabad, Faisalabad, Multan, Peshawar, Quetta or Other)
and can change it from **You**. It is self-declared. The app never asks for location.

- **City-only battles:** when starting a battle you can switch on "Only <your city> votes". Everyone can read the
  result, only people in that city can vote. Enforced by the database, not just the app.
- **By city:** a battle's result shows how each city voted. The database hides a city until it has 3 votes on
  that battle, so a small number never points at one person.
- **City War:** votes per city over the last 7 days, on Home and under Battles, Leaders. A city appears at 3 votes.
  "Other" never competes.
- To change the 3-vote minimum, edit `battle_city_split` and `city_war` in `schema.sql` before running it.
- The city list lives in two places: `schema.sql` and `lib/data/cities.dart`. Change both together.

## Friends and chat

- Everyone gets a unique username at sign-up. Others find them by username or name (starts with) from
  **Friends, Add**. Strangers are only visible through that search; their profiles open up after a request.
- A friend request must be accepted. Only friends can message each other. Either side can unfriend, and
  **Block** ends the friendship, wipes undelivered messages, and stops requests and messages both ways.
- **Chats live on the phones.** A message sits in the `messages` table only until the other phone collects
  it; the phone saves it, then deletes the server copy. Each chat keeps the newest 500 messages on the phone.
- Your side of a chat is saved the moment you send. If the other person never opens the app, the message waits
  on the server. To clear anything older than 30 days, run once in a while:
  `delete from public.messages where created_at < now() - interval '30 days';`
- **Blocked people** (You tab) lists who you blocked and lets you unblock them. Unblocking lets you find
  each other again; it does not bring the friendship back.
- **Taste match:** friends who voted in at least 3 of the same battles show "NN% match" in the friends list
  and chat header. The server computes it (`taste_match`); you only ever see a friend's agreement count,
  never their individual votes. Only battles that closed before today count, so a friend cannot vote, ask
  again and read your side in one battle from the change. A new pair of friends sees a match from the next
  day on.
- **Spam limits** (enforced in the database, not just the app): see "Rules the database enforces" below.
- It all fits the free plan: text only, and delivered messages are deleted.
- Messages are not end-to-end encrypted. Anyone with admin access to your Supabase project could read the
  ones still waiting for delivery. Say so in your privacy note.
- No push notifications when the app is closed (that needs Firebase, added later). In an open chat new
  messages appear at once; elsewhere in the app within 30 seconds, and friend requests within a minute.
  Only an open chat holds a live (Realtime) connection, so the free plan's 200 limit counts only people
  chatting at that moment; past 200 a chat falls back to checking every 5 seconds.
- On iPhone, Safari clears a website's saved data after 7 days without use. Tell iPhone users to use
  **Share, Add to Home Screen**, which keeps chats.

## Music sources and how many people they can serve

- **Apple (iTunes Search):** search, covers, 30 second previews. Free, no key. Each phone calls it directly,
  so the limit (about 20 searches a minute) is per person, not shared.
- **Audius:** full songs. Free, no key needed (the app sends `app_name=VibeSync`). The free plan allows 10
  requests a second and 500,000 a month; a free API key from api.audius.co/plans raises nothing but helps
  Audius contact you. Audio streams straight from Audius to the phone, so it never touches your Supabase
  bandwidth. A battle stores only the Audius id, so playing it costs no search at all.
- **Jamendo (optional):** free Creative Commons indie music. Make a free client id at devportal.jamendo.com
  and put it in `JAMENDO_CLIENT_ID` (it is a public identifier, like the Supabase publishable key; never put the
  client secret anywhere). Works on phones and the web (its API answers browsers). Jamendo's API terms
  (devportal.jamendo.com/api_terms_of_use) allow **non-commercial use only**, and count any money the app takes,
  donations included, as commercial: so the source switches itself off as soon as any `DONATE_*` value is set.
  To take payments you would need a licence from licensing@jamendo.com. The terms also ask that every song
  credits its creators and Jamendo and links to its page there: rows show the licence and link to the track page,
  and the full player links to it for Jamendo songs.
- **Internet Archive:** Creative Commons music, found by search (`lib/data/archive_music.dart`). Free, no key,
  browser calls allowed. A search is one request plus one per hit (at most 10), the slowest answering in a
  few seconds. Only music collections, only openly licensed, never the non-commercial licences (the app asks
  for coffee money), and only with a creator to credit. Rows show "CC BY 4.0 · Internet Archive" and link to
  the item's page. These songs are listen only: they cannot be liked, put in playlists or battled, so no
  database rule changed. Every failure is "no results". To switch it off without code, put
  `"ARCHIVE_OFF": "true"` in `env.json` and rebuild.
- On Audius, many famous songs are uploaded by people who do not own them. The app labels every full song
  with its uploader. When an Apple song plays, the app swaps in a full Audius upload of it while the clip plays
  (`findFullSong`, `pickFullSongMatch` in `free_music.dart`): the artist's own upload first, else a full-length
  upload whose title and uploader match, never a remix, cover, beat or short clip. The full player says "Full song
  uploaded by ..." when the uploader is not the artist. To go back to artist-only matching, drop the second loop
  of `pickFullSongMatch`.

## Rules the database enforces (safety)

- `created_at` is always the server's clock; a phone cannot back-date or future-date a battle, vote, message,
  friend request or coffee entry.
- Each battle side must look exactly like the app writes it (name and artist up to 80 characters, only
  Apple artwork and Apple preview links, under 2 KB), so one bad row can never break the list for everyone.
- City: the first change after sign-up is free, then once every 30 days, so nobody hops cities to vote in
  every city-only battle or pad another city's totals.
- `are_friends` and `is_blocked_between` only answer about the person asking.
- Sign-up checks `username_available` first and says so when a username is taken.
- Liked songs and playlists are private: only their owner can see, add or remove them. At most 2,000 likes,
  50 playlists, 500 songs a playlist and 2,000 playlist songs in all, each saved song under 1 KB. Only playable
  songs (a full free song or an Apple preview) can be saved. The limits are triggers with a lock per person, so
  a many-row request or many requests at once cannot get past them (`abuse_test.sql` checks both).
- A Google account's made-up username can be swapped once (`claim_username`); after that the username stays.
- Rate limits that survive deleting the rows (kept for a day in `action_log`, which the app cannot read or
  write): chat messages 30 a minute and 1,000 a day, friend requests 10 a minute and 50 a day, new battles
  5 a minute and 10 a day, coffee pledges 5 a minute and 20 a day, reports 5 a minute and 20 a day, profile
  picture changes 2 a minute and 10 a day, people searches 30 a minute and 500 a day. One person's parallel
  requests wait for each other, so they cannot slip past a limit together. The app shows the database's own
  message ("Slow down: ...") when one is hit.
- Signed-out callers (anyone holding the publishable key, which ships inside the app) can read no table or
  view at all; the only thing they can call is `username_available` for the sign-up form.
- A friend request shows the sender's profile to the person asked. The sender sees the other person's photo
  and bio only once they accept; until then the "Waiting for a reply" list comes from `my_sent_requests`, which
  returns only what search already shows (name, username, city).

## Tests and capacity

Both need PostgreSQL 16 installed locally (`initdb` a throwaway data folder and start it on port 55432).
Neither ever touches the real project.

- `python supabase/tests/run.py` runs every security suite in `supabase/tests/` in a fresh database:
  who can read and change what, the limits, sign-up and the library.
- `python supabase/tests/load/run.py` loads 200 people, 300 battles and 1,000 friendships, then runs the
  app's real requests through the real rules (Home feed, votes, likes, library, chat, Friends) over 15
  connections, the size of Supabase's pool. On a laptop (December 2026) it held 670 actions a second with
  95% of them under 20 ms, and did about 2,500 a second flat out (where the 30-messages-a-minute limit starts refusing the busiest simulated senders, as it should). 200 people tapping once every 3 seconds
  is about 67 a second. The free Supabase server is slower than a laptop and the phone adds its network
  time, but there is room to spare.
- Free plan ceilings that matter at this size: 200 live connections at once (only an open chat holds one,
  and it closes 2 minutes after the app goes to the background), 2 million live messages a month (only new
  chat messages go live; vote counts are fetched when Home or Battles opens, at most once a minute, and after
  your own vote), 5 GB of downloads a month, 500 MB of data, and the project pauses after 7 days with no
  visits.

## Thanking coffee buyers

- When you confirm a coffee and the buyer chose "Show my name", the database sets `profiles.supporter`, and
  their picture gets a thin lime ring wherever friends see it (and on their own profile). Nobody can set it
  themselves. Their own profile also earns the "Coffee buyer" badge.
- After a vote, the app mentions coffee only at a happy moment (the 5th vote, every 20th after, or the first
  vote on day 3 or 7 of a streak), at most once a day, as one quiet line under the result. No pop-ups.

## Reports, hidden battles and deleted accounts

People report from the "⋯" on a battle, the menu in a chat, a friend request (Decline, Report), or by pressing
and holding a message. Reports go to the `reports` table; nobody can read it through the app.

Look at new reports (SQL editor):

```sql
select r.created_at, r.target_kind, r.reason, r.note, r.evidence, p.username as reporter, r.target_id
from public.reports r left join public.profiles p on p.id = r.reporter
where r.status = 'open' order by r.created_at desc;
```

- A **message** report carries the text the reporter saw (`evidence`), because delivered messages are deleted
  from the server. Treat it as their claim.
- A **battle** someone started is hidden at once when 3 different people whose accounts are older than three
  days report it (`battles.hidden`), so a few fresh throwaway accounts cannot empty the feed. Battles you seeded
  (no creator) are never hidden by reports; check the list above and delete one yourself. Bring one back with
  `update public.battles set hidden = false where id = '<id>';` or delete it.
- To remove a **person**, delete them under Authentication, Users. Everything of theirs goes with them.
- Mark a report handled: `update public.reports set status = 'done' where id = '<id>';`

A creator can remove their own battle in its first hour (the "⋯" on it).

**Delete account** (You, at the bottom) asks for the username, then removes the login, profile, photo, friends,
blocks, waiting messages, own votes, likes, playlists and coffee pledges never confirmed. Vote totals keep their
numbers, battles stay without a name, reports they filed stay without a name (notes on closed ones are cleared),
and confirmed coffees stay on the board as Anonymous. The phone's copy of that account's chats, streak and
recently played songs is wiped. On the web, Sign out also asks whether to remove chats and recently played
songs from the browser, for shared computers.

**Forgot password** works once real emails are set up (section 3c, Brevo): Supabase's built-in email only
reaches your own team's addresses. Until then, reset a password for someone from Authentication, Users.

## Profile photo, name and bio

- **You tab, Edit profile** changes your photo, name and one-line bio. Your username stays fixed because friends
  find you by it. The database enforces it: only `name`, `city`, `bio` and `avatar` can be updated, name 1 to 40
  characters, bio up to 80, picture up to 40,000 base64 characters, and 2 picture changes a minute, 10 a day.
- **No file storage needed.** The phone shrinks the photo to about 190 px (a few KB) and the app stores it as text
  in `profiles.avatar`. `avatar_v` goes up each time the picture changes, so a phone downloads a friend's picture
  only when it is new and keeps it. The regular friends refresh carries just the version number, so it stays
  well inside the free 5 GB monthly transfer.
- Only you and people you are connected to can read your profile row, so strangers never see your photo. Search
  results show a lettered circle until you connect.
- The photo picker needs no special permission on Android. The web build opens the browser's file chooser.

## Buy me a coffee: the coffee board

The app never handles money, so it cannot know who paid. The board works like this:

1. A person pays you by JazzCash, Easypaisa, Raast or bank, from their own app.
2. In VibeSync they tap **I bought a coffee**, enter the amount and how they paid, and choose whether to show their
   name. That adds a **pending** pledge. Pending pledges count for nothing and nobody sees them.
3. **You** open your wallet, find the payment, then confirm it. Only confirmed coffees reach the city ranking
   and the supporters wall. People cannot confirm their own.

To confirm, open **Table Editor, donations** and set `status` to `confirmed` (or `rejected` if you cannot find the
payment). Or in the SQL editor:

```sql
-- what is waiting
select id, amount, method, reference, city, created_at
from public.donations where status = 'pending' order by created_at;

-- confirm one
update public.donations set status = 'confirmed' where id = '<paste the id>';
```

Match the amount and the transaction id the person typed (`reference`) against your wallet before confirming.
A person can have 5 pledges waiting at a time and can withdraw a pending one. Cities appear as soon as they have a
confirmed donation; "Other" never competes. The ranking is by total rupees; a name shows only if the donor allowed it.

## Looking at your numbers

- **Authentication, Users**: how many people signed up.
- **Table Editor, votes**: every vote (count rows for total votes).
- **Table Editor, battles**: `votes_a` and `votes_b` per battle.

## Daily content

Start a battle from the app (**Battles, New battle**), or copy one `insert` from `seed.sql` into the SQL editor and
change the sides and the `interval`. A battle can run up to 8 days.
