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
| `MAPBOX_GLOBE_STYLE` | `mapbox://styles/mapbox/standard-satellite` | Its day/night light preset follows the phone's dark mode. |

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
flutter test        # renders every state at 390×844 and 360×640, light and dark (fails on any overflow), plus the link logic
```

Country choices come from `lib/src/models.dart` and stay selectable even when a country has no current headlines. The picker uses full-width rows on phones and a two-column layout on wider screens, with room for larger text.

To capture the reviewed picker and headline states:

```sh
flutter test --dart-define=UI_REVIEW_CAPTURE=true test/country_ui_test.dart
```

Images are written to `build/ui-review/`. These are widget renders with local test data and an SDK font; the live Mapbox surface and downloaded production fonts require a device check. The tests also cover country selection, enlarged text and muted panel-text contrast over light and dark backgrounds. Design direction is recorded in `.impeccable.md`.

## Logo and app icons

The logo SVGs are in `assets/brand/`. After changing them, rebuild the Android and iOS icons and splash images:

```sh
flutter test tool/brand_icons.dart   # renders every PNG with Flutter's SVG renderer
python tool/strip_alpha.py           # iOS icons must have no alpha (needs Pillow)
```

## Code map

| Path | What it does |
|---|---|
| `lib/main.dart` | Entry point: Mapbox token, light and dark themes |
| `lib/src/app_state.dart` | One `ChangeNotifier`: stories, where the reader is (country, headline, open claim, trending, history), their claims, marks, reports and voices, the status filter, the camera; polls the API every 60 s and on resume |
| `lib/src/api.dart` | `GET /api/clusters`, `GET /api/voices`, `POST /api/clusters/:id/voices` |
| `lib/src/models.dart` | API shapes → `Story`; mood colours, formatting, country list |
| `lib/src/links.dart` | The mind map: claims, the seven statuses, Against/Support pages (reported and off-topic claims sink), emotions, the voice limit, what the reader added (kept on the phone), saved activity and trending |
| `lib/src/history.dart` | History per cycle and per country (votes, claims or voices), cycle labels, a country's month of headlines |
| `lib/src/glyphs.dart` | Status, emotion and platform icons |
| `lib/src/geo.dart` | Places a headline's claims on the map around its city, level by level |
| `lib/src/recorder.dart` | 20-second mic recording to a temp file |
| `lib/src/sfx.dart` | Tap, vote and recording sounds, synthesised in code |
| `lib/src/visual_utils.dart` | Stable variation for decorative gradients and animation timing only |
| `lib/src/history_data.dart` | Saved cycle totals and country history returned by the API |
| `lib/src/shell.dart` | Globe underneath, the screen and toast on top; Android back steps out one level at a time |
| `lib/src/widgets/globe.dart` | Mapbox globe: country pins and groups, cycling country cards, headline pop-outs, claims as link previews on the map (trending ones glow, hidden statuses fade), the History map's country glows |
| `lib/src/widgets/claim_card.dart` | Claim previews and thumbnails; the open claim card (vote, full post, voices with filters, record with a status, report, add a claim); the headline card (Grok, cycle, feelings, sides, who joined) |
| `lib/src/widgets/parts.dart` | Glass panels, buttons, labels and toasts |
| `lib/src/screens/main_screen.dart` | The one screen: welcome, country bar and picker, states, crumbs with Trending and Just the map, the ✓/✗ status filter, the open card over the map, What's trending |
| `lib/src/screens/history_page.dart` | History as its own page: this headline's 12-hour cycles by votes, claims or voices, a tapped country, or the country's 30 days |

## Data sources

Live from mapvot-api:
- Headlines, summaries, articles, sentiment and the current cycle.
- Saved claims, marks, reports and cumulative voice feelings from `/api/clusters/:id/links`; actual participant countries from `/api/clusters/:id/participants`.
- Actual hourly trending activity from `/api/clusters/:id/trending`.
- Recorded cycles and country totals from `/api/clusters/:id/cycles`, and issues from `/api/countries/:cc/month`. History shows only returned records, dates and counts.
- Public voice recordings. A clip needs actual audio to play. Microphone errors stop recording instead of creating a silent clip. All six voice feelings are sent unchanged.

On this device only:
- Claims you add, your marks, reports and +1s; they are excluded from API headline totals until saved on the server.
- The local recording limit, failed audio uploads awaiting Retry, and home country.

There are no generated votes, reports, participants, voice clips, trending ranks or past cycles. Empty API results remain empty. Failed requests show unavailable/retry states. Before saved claims load, real source articles can appear with zero engagement. Decorative gradients and animation timing use stable visual variation; they never determine displayed activity.
