# mapvot-mobile

Flutter app for Mapvot: today's news on a satellite globe, coloured by how the world feels about each story.
It's the phone UI from the Mapvot Phone Prototype, the same design as [mapvot-app](https://github.com/FORHU/mapvot-app) (web).
It talks to [mapvot-api](https://github.com/FORHU/mapvot-api) directly.

Android and iOS only: the Mapbox Flutter plugin has no web or desktop build.

## Run it

```sh
cp env.example.json env.json      # then put your public Mapbox token (pk.…) in it
flutter pub get
flutter run --dart-define-from-file=env.json
```

| Setting | Default | |
|---|---|---|
| `MAPBOX_TOKEN` | none | Public Mapbox token. Without it the globe shows a placeholder; everything else works. |
| `MAPVOT_API_URL` | `https://api-dev.mapvot.com` | mapvot-api base URL. |
| `MAPBOX_GLOBE_STYLE` | `mapbox://styles/mapbox/standard-satellite` | Its day/night light preset backs Settings → Map style. |

`env.json` is git-ignored. These settings are compiled into the app, so only put public values in them.

**iOS:** Mapbox needs iOS 14 or later. After the first `flutter build ios` generates `ios/Podfile`, set `platform :ios, '14.0'` in it.

## Release (Play Store)

1. Create the upload keystore once, keep it out of the repo, and back it up (losing it means no more updates):
   ```sh
   keytool -genkey -v -keystore ~/mapvot-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. `cp android/key.properties.example android/key.properties` and fill in the passwords and keystore path. `key.properties` is git-ignored.
3. Bump the build number after `+` in `pubspec.yaml` `version:` for every upload.
4. Build the bundle with production settings in `env.json` (check `MAPVOT_API_URL`):
   ```sh
   flutter build appbundle --release --dart-define-from-file=env.json
   ```
5. Upload `build/app/outputs/bundle/release/app-release.aab` in Play Console, with Play App Signing on.

Without `android/key.properties`, release builds are signed with the debug key, so `flutter run --release` still works, but Play rejects the bundle.

### From GitHub Actions

`.github/workflows/release-android.yml` builds the signed bundle and uploads it to Google Play. Push a tag (`git tag v0.1.1 && git push --tags`) for the internal track, or run **Release Android** from the Actions tab and pick a track. The versionCode is `100 + run number`, so it always goes up.

Secrets live in the `play-store` environment:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `base64 -i ~/mapvot-upload.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password (same for the key) |
| `ENV_JSON` | Contents of `env.json` |
| `PLAY_SERVICE_ACCOUNT_JSON` | Google Cloud service-account key with "Release apps to testing tracks" in Play Console |

`.github/workflows/ci.yml` runs `flutter analyze` and `flutter test` on every pull request and push to `main`.

## Checks

```sh
flutter analyze
flutter test        # renders every screen at 390×844 and 360×640, light and dark; fails on any overflow
```

## Code map

| Path | What it does |
|---|---|
| `lib/main.dart` | Entry point: Mapbox token, light and dark themes |
| `lib/src/app_state.dart` | One `ChangeNotifier` for stories, navigation, preferences, own clips/picks/evidence; polls the API every 60 s and on resume |
| `lib/src/api.dart` | `GET /api/clusters`, `POST /api/clusters/:id/ratings` |
| `lib/src/models.dart` | API shapes → `Story`; mood colours, formatting, country list |
| `lib/src/sample.dart` | Sample data (see below); same generator as the web app, so both show the same numbers |
| `lib/src/recorder.dart` | 20-second mic recording to a temp file |
| `lib/src/shell.dart` | Globe underneath; the current screen, sheet and toast on top; Android back handling |
| `lib/src/widgets/globe.dart` | Mapbox globe: story dots, selection ring, vote arcs, NASA night lights, headline cards |
| `lib/src/widgets/parts.dart` | Glass panels, buttons, badges, tab bar, story rows, voice clips |
| `lib/src/screens/home.dart` | Welcome, globe home with the story deck, expanded story, settings |
| `lib/src/screens/screens.dart` | Search, Voices, record → rate → sent, Pulse, Today in 60 seconds, Evidence map |

## Live vs sample

**Live from mapvot-api:**
- Stories, the 12-hour cycle, and mood (sentiment) scores.
- Articles and reader ratings. Picking two indicators posts them to the API under a random per-install id (`x-mapvot-rater`), so rating again replaces the earlier picks.

**Sample (marked "Sample" in the UI) until the API serves it:**
- Other people's voice clips.
- Where the votes came from, and the arcs on the globe.
- Indicator bars, only when an older API sends no ratings.

**On this device only:**
- Your own clips, which delete themselves after 30 minutes.
- Evidence links you attach.
- Your preferences.
