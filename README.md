# VibeSync

A music discovery and social battle app, built with Flutter and Supabase.

Semester project, Mobile Application Development (CSC303), Fall 2026
COMSATS University Islamabad, Lahore Campus

| Member | Role |
|---|---|
| Muhammad Abdullah | Group leader |
| Sarmad Azam | Group member |

## Links

| | |
|---|---|
| Live app | https://vibesyncapp.pages.dev (any modern browser, phone or laptop) |
| Install on a phone | https://vibesyncapp.pages.dev/get |

## Run it

You need Flutter 3.47 or newer. Run these in this folder:

```powershell
flutter pub get
flutter run -d chrome
```

Without any settings the app starts in **demo mode**: sample people and sample votes, no login needed.

To use the real server (login, shared votes, chat), pass the settings file:

```powershell
flutter run -d chrome --dart-define-from-file=env.json
```

`env.json` holds public values only: the project address, the publishable key and the Jamendo client id.
The database rules decide what a signed-in person may read or change, so this key gives no special access.

## Android

```powershell
flutter build apk --debug --dart-define-from-file=env.json
```

A release APK needs the signing key, which is private and is not in this repository. See `supabase/SETUP.md`.

## Tests

```powershell
flutter analyze
flutter test
```

`supabase/tests/run.py` runs the database tests. It needs PostgreSQL 16 on the same computer.
`test/web_player_test.dart` runs the audio player in a real browser: `flutter test --platform chrome test/web_player_test.dart`.

## Change the app and put it live

GitHub Actions builds the web app and deploys it to Cloudflare Pages.

1. Make the change on a branch and check it: `flutter analyze`, `flutter test`.
2. Push the branch and open a pull request. GitHub runs the app tests, the database tests and a web build.
3. Merge into `main`. The same checks run again, then the site is deployed. If a check fails, the old version stays online.

Two things do not go through GitHub:

- **Database changes.** Edit `supabase/schema.sql`, add a test in `supabase/tests/`, then run the new SQL once in the
  Supabase SQL Editor. The pipeline tests the schema but never touches the live database.
- **A new Android APK.** Build it on the computer that has the signing key, with a higher build number than the last one:
  `flutter build apk --release --split-per-abi --build-number=<n> --dart-define-from-file=env.json`.
  Copy the arm64 file as `VibeSync.apk` and the armeabi-v7a file as `VibeSync-older-phones.apk` into a fresh `build/web`, then run
  `npx wrangler pages deploy build/web --project-name=vibesyncapp --branch=main`. Later web deploys keep the APKs that are live.

The pipeline needs two repository secrets: `CLOUDFLARE_API_TOKEN` (made from the "Edit Cloudflare Pages" template) and
`CLOUDFLARE_ACCOUNT_ID`.

Never commit `android/key.properties`, any `.jks` or `.keystore` file, or a Supabase secret or service_role key.

## Folders

| Folder | What is in it |
|---|---|
| `lib/core` | Settings, theme, light and dark mode |
| `lib/data` | Supabase calls, music search, player queue, local storage |
| `lib/features` | One folder per screen: auth, home, discover, battles, friends, player, library, you, donate |
| `lib/ui` | Widgets shared by several screens |
| `supabase` | Database schema, push function, set-up guide and database tests |
| `test` | App tests |
| `packages/just_audio_web` | The web audio package with one fix (see the comment in `pubspec.yaml`) |
| `web`, `android` | Platform files |

## Music sources and credit

- Apple iTunes Search API: song search, covers and 30 second previews
- Audius: full songs, uploaded by Audius users; the player names the uploader
- Jamendo and the Internet Archive: Creative Commons music, with the artist and licence shown
- Cover Art Archive: album covers

VibeSync stores no audio files. A song with no full upload plays as a 30 second clip, marked "Preview".
