# VibeSync

Music discovery and social battles. Flutter app, UI first.

**Status:** all screens are built and run on demo data. There is no backend yet.

## Run

```powershell
flutter pub get
flutter run -d chrome        # quickest way to look at it
flutter run                  # Android emulator or device
```

On a wide window the app stays phone-width and centred.

## Run on a phone (no Play Store)

**Android, sideload the APK**

```powershell
$env:ANDROID_HOME = 'D:\Android'
flutter build apk --release
```

The file is `build/app/outputs/flutter-apk/app-release.apk`. Send it over WhatsApp or Drive. On the phone,
allow "Install unknown apps" for the app you opened it from, then install. Updates: build again and resend.
The release build needs the `INTERNET` permission (already in `AndroidManifest.xml`) for covers and fonts.

**Any phone, including iPhone: host the web build**

```powershell
flutter build web --release
```

Upload `build/web` to any static host (GitHub Pages, Cloudflare Pages, Firebase Hosting). Friends open the
link and use "Add to Home Screen". No store, no install file.

**Play Store later**: needs a one-time developer account fee and a signed app bundle. Not needed for a semester demo.

**Friends being connected is a backend job.** Today every friend, feed post and vote is demo data stored in
the app, so two phones never see each other. Accounts, follows, shared votes and the feed need Supabase
(auth, tables, Realtime). Until that exists the APK is a working preview, not a social network.

## Change the app and put it live

The live site is https://vibesyncapp.pages.dev (Cloudflare Pages). GitHub builds and deploys it.

1. Make the change in `lib/` (or `web/`, `supabase/`), then check it on your laptop: `flutter analyze`, `flutter test`.
2. Commit and push to a branch, open a pull request. GitHub runs the app checks, the 300+ database tests and a web build.
3. Merge the pull request into `main`. The same checks run again, then the site is deployed (about 5 minutes).
   Watch it under the repository's **Actions** tab. A red run means nothing was deployed.

Two things do not go through GitHub:

- **Database changes.** Edit `supabase/schema.sql` and add a test in `supabase/tests/`, then run the new SQL once in the
  Supabase SQL Editor. The pipeline only tests it, it never touches the live database.
- **A new Android APK.** It must be signed with the key in `D:\vibesync-keys`, which never leaves the laptop.
  Build it (see above), copy `VibeSync.apk` and `VibeSync-older-phones.apk` into `build\web`, then deploy that folder with
  `npx wrangler pages deploy build\web --project-name=vibesyncapp --branch=main`. Later web deploys keep the APKs that are live.

One-time setup of the pipeline: repository secrets `CLOUDFLARE_API_TOKEN` (Cloudflare token from the "Edit Cloudflare Pages"
template) and `CLOUDFLARE_ACCOUNT_ID`. `env.json` is committed on purpose and holds public values only.

Never commit: `android/key.properties`, any `.jks` or `.keystore`, or a Supabase service_role / secret key.

## Screens

| Tab | What is in it |
|---|---|
| Home | Soundprint poster, friends listening, today's battle (vote here), best taste match, weekly numbers |
| Discover | Live search, genre filter, trending, artists, "from the vault", album sheet (save, start a battle) |
| Battles | Colour-flood swipe deck, live list, my votes, leaders, create-a-battle sheet, battle detail with vote and results |
| Friends | Feed (now playing, recommendations, threads, votes, reactions), taste matches, match breakdown |
| You | Profile, streaks, crowd match record, blocked people, Soundprint (demo), library, badges, shareable card |

## Design decisions

- **Warm black, cream, one acid-lime accent, and colour from the music.** Battles flood their screen with the dominant colour of their covers (`lib/ui/cover_tint.dart`: sampled from the real cover, the poster's loudest colour until it loads, a calm neutral for cream or black covers). Dragging the poster pulls the whole screen toward the colour of the cover you lean to. The rest of the app stays warm black.
- **Four type voices.** Bricolage Grotesque for headlines and big numbers, Instrument Serif italic for personality names, Instrument Sans for reading, DM Mono for labels and counts. Tokens live in `lib/core/theme.dart`.
- **Text-only bottom bar.** No icon set. A lime dot on BATTLES means today's battle has no vote from you yet.
- **Real covers from the Cover Art Archive**, found by MusicBrainz release-group id (`ArtSpec.mbid`). Underneath sits a generated poster (`lib/ui/cover_art.dart`, eight layouts times ten palettes) that shows while a cover loads, offline, or when an album has no cover.
- **Any song, any album.** Search (New battle, Discover) uses Apple's free iTunes Search API: no key, no account, Pakistan's store first, so Coke Studio, Atif Aslam, Talha Anjum, Hasan Raheem all come up with real artwork. Battles can be song vs song, album vs album, artist vs artist or genre vs genre (`lib/data/music.dart`).
- **Full songs, free and legal.** Audius (an open streaming network where artists upload their own music) plays complete songs on phones and the web, no key needed (`lib/data/free_music.dart`). Search shows "Full songs on Audius" next to Apple's results, Discover has "Trending full songs", battles can be made from them, and when you play an Apple song the app looks on Audius for a full upload of it (the artist's own first, else a full-length upload that matches title and artist, never a remix, cover, beat or short clip) and swaps it in while the 30 second clip plays, keeping the position. A mini player under the pages shows progress with pause and close. Jamendo (Creative Commons indie music) switches on with a free `JAMENDO_CLIENT_ID`, on phones and the web, and switches itself off once any `DONATE_*` payment detail is set (its API terms allow non-commercial use only). Mainstream songs on Audius are often re-uploads by other people: the app shows the uploader's name, and the full player says "Full song uploaded by …" whenever the uploader is not the artist.
- **Listen before you vote.** Every song, album and demo battle carries Apple's 30 second preview; a round play button sits on the covers (`lib/data/player.dart`, `lib/ui/preview_button.dart`, one preview at a time, stops when the app goes to the background). Credit "Preview and artwork from Apple Music" is shown; a public launch should also link each song to Apple Music.
- **Safety basics.** Report a person, a battle or a message (`lib/ui/report_sheet.dart`); three reports hide a battle until you look; creators can remove their battle in its first hour; Decline and block on friend requests; Delete account with a clear list of what goes and what stays (`lib/data/safety.dart`); a Privacy and rules page (You, and the sign-in screen).
- **Swipe battles.** Battles opens on a deck: one battle per screen, big tilted covers in cream sleeves. Drag the poster toward your pick or tap a name. The result lands with confetti (`lib/ui/confetti.dart`, skipped when the phone asks for reduced motion) and the next battle arrives in its own colour.
- **Profile.** Photo (shrunk on the phone, stored as small text, no file storage), name, one-line bio. A profile meter that starts at 2 of 6 because signing up and picking a city really are done, six badges earned only from real actions (`lib/data/progress.dart`), and a "3 battles waiting" strip on Home that says what is true about your streak.
- **Reasons to come back, all honest.** A daily vote streak and today's progress segments (`lib/data/habit.dart`, kept on the phone only, nothing is sent), a gentle "vote to keep your streak" line only while a streak is alive, "your picks matched the crowd in X of Y battles" once there are three battles with enough votes, and "Challenge a friend" after a vote, which copies "I picked A over B. Your turn" plus the battle link. No fake counts, no guilt copy, no push notifications yet.
- **Friends and chat.** Find people by username, request and accept, chat one to one, send a battle into a chat. Chat history is kept on the phone (`lib/data/local_store.dart`); the server only relays until delivery.
- **Fits the screen it is on.** Under 760 px wide it is the phone app with the bottom bar. From 760 px (tablets, laptops) the navigation moves to a side bar and pages sit at a readable width; from 1000 px Home splits into a main and a side column and battle lists become a grid (`lib/ui/responsive.dart`). The battle screen's colour fills the whole window while the poster stays centred.
- **Colour everywhere, not only on battles.** Battle lists are cards washed in their covers' colour with tilted sleeves; each city has its own team colour in the City War (`cityColor` in `lib/data/cities.dart`); the invite card is lime; empty Friends shows real covers instead of a blank screen.
- **Buy me a coffee.** A coffee button (Rs 249 a cup by default, set `COFFEE_PRICE`; 1, 2 or 3 cups, or a custom amount) that shows your JazzCash, Easypaisa, Raast, bank or a link, "I bought a coffee" entries that you confirm by hand, and a coffee board that ranks cities in cups and lists buyers. Optional monthly goal bar (`COFFEE_GOAL`), a lime ring and badge for confirmed buyers who agreed to be named, and one quiet coffee line after a vote at happy moments, at most once a day. The database tables keep their old `donations` names.
- **Cities.** Pick a city at sign-up. City-only battles, results split by city, and a weekly City War.
- **Results appear after you vote.** The bar sits at 50/50 until you pick a side.
- Hairline rules on the dark screens, flat colour on the battle screens, no shadows, no glass, no gradients.

## Structure

```
lib/
  core/theme.dart          colours, type, layout constants
  data/models.dart         the shapes the backend must return
  data/mock.dart           demo data (replace with Supabase / MusicBrainz)
  data/providers.dart      Riverpod: battles, saved albums, feed
  ui/                      cover art, avatars, tabs, vote bar, rings, charts
  features/                home, discover, battles, friends, you, shell
```

## What is fake

- Everything in `data/mock.dart`: albums, friends, match scores, listening hours.
- The battle counts that tick up every few seconds. `BattlesNotifier` simulates what Supabase Realtime will do.
- Sharing copies text to the clipboard. Exporting the card as an image is the next step (RepaintBoundary, `toImage`, share sheet).

## Next steps

1. Supabase auth and tables for users, battles, votes, posts.
2. MusicBrainz search behind `DiscoverScreen`. The 18 demo albums already carry their MusicBrainz ids; a search result would supply the id for any other album.
3. Compute taste compatibility for real (weighted overlap of artists, genres, albums) in the FastAPI backend.
4. Push notifications (needs Firebase and is not free to set up for iPhone) so a streak can remind people.
5. Play a 30 second preview inside the app (free iTunes Search API, no key) so people do not leave to listen before they vote.
6. Bundle the four fonts as assets. `google_fonts` downloads them at runtime, which needs a network on first launch.
