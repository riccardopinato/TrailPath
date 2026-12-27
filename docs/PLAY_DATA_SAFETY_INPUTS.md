# TrailPath — Google Play Data Safety and permission mapping (UNVERIFIED)

Source baseline: `main@cda2af9a7c583e4adeac7c5d522fbb447e91fa1f` (9 Dec 2026).
This is a technical inventory, not a Google Play declaration or privacy policy.

## Local and network data

- Locally stored using Drift: saved routes, recorded activities/track geometry, app settings, offline regions and Back to Car position. Native backup and data extraction rules are disabled in inspected source.
- Explicit network operations: MapLibre/OpenFreeMap map requests, place search via Nominatim, waypoints to OSM routing provider, elevation coordinates to Open-Meteo. External services can see the request/connection data needed for their service. Confirm caching, IP and retention with provider documentation.
- GPX and location sharing occur through a user-invoked share sheet. Confirm access in actual build and ensure no covert upload of private track history.
- Direct Flutter dependencies include geolocator, maplibre_gl, http, permission_handler, file_picker and share_plus. Inspect transitive native SDKs before completing Data Safety.
- Source reports **no** ad SDK, billing, account login or first-party cloud sync. Conditional assertions must be revisited on the signed release artifact.

## Android permissions in current checked-in manifest

| Permission | Source reason to verify | Play / UX work |
| --- | --- | --- |
| `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION` | User-triggered GPS recording, map position, navigation and Back to Car | Just-in-time runtime consent; precise/approximate; refusal and revoke; privacy disclosure |
| `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION` | Active GPS track recording/navigation in user-visible FGS | Confirm actual FGS type and service in *merged* manifest, notification, start/stop, Play FGS form and video |
| `POST_NOTIFICATIONS`, `WAKE_LOCK` | Active tracking notifications and recording reliability | Test Android 13+ consent denial, OS restrictions, battery optimization |
| `INTERNET` | Map, routing, geocoding and elevation requests | Validate TLS, external provider requests and privacy text |

**Do not claim `ACCESS_BACKGROUND_LOCATION` is requested**: it is not present in the inspected source manifest. Verify the merged AAB and whether the app's intended background behavior triggers Google Play's additional review requirements. Do not silently add location permissions.

## Release requirements — evidence still missing

- Release AAB and SHA-256, permanent signing identity; CI APK/unsigned fallback does not satisfy this.
- Live targetSdk from final Gradle/Flutter toolchain (source uses `flutter.targetSdkVersion`).
- Internal testing, physical Android GPS across background/locked screen, location denial, OEM battery modes, notification & map offline.
- Exact provider terms/attributions (MapLibre tiles, geocoding, routing and elevation); rate limits and uptime suitability for commercial Play use.
- Privacy Policy public HTTPS and reachable from the app; Data Safety owner questionnaire (retention, deletion, sharing, encryption) reviewed.
- No STOREREADY/PASS in Release Kit from this inventory.

Sources: `README.md`, `docs/PRIVACY.md`, `android/app/src/main/AndroidManifest.xml`, `pubspec.yaml`.

## Source delta — retained recording drafts after save failure

At `a1b16ecb86b3a17ce1dd7cf755c7f25398cacaa9` (#59), local location records include **unfinished recording drafts**, not just activities explicitly saved by the user. `lib/features/recording/application/recording_controller.dart` (blob `55d5e23b230ac2117cbbf94b20382170091bd823`) awaits the final trace write to its existing draft before terminal finalization and retains the stopped trace in memory for retry on save failure. If the draft write succeeds and finalization fails, the persisted final trace remains recoverable; if the draft write itself fails, do not assume all final points were persisted. On restart a recoverable draft is restored paused; explicit discard is available for that recovered draft, not while a stopped save is pending. `lib/core/database/app_database.dart` (blob `017327a301c7f9dd3171083c3c1c4aee825658ce`) stores activity drafts locally and provides draft/activity deletion. Do not promise that stopping without a successful final save erases location history. Verify synthetic interrupted/failure/recovery/discard and clear-data paths, including retention, exact persisted fields and no automatic upload of drafts. The user-facing privacy draft should distinguish autosaved/unfinished recordings from completed activities before approval.

Manifest blob `f4a8c256d1bd25ac0b1a8f663bb13566ec02f32a` and exclusion rules blob `224515d8b15faaaff5fbe052391b855b0429ceb2` remain unchanged; platform backup disabled does not establish at-rest encryption or physical/OEM behavior. No release, SDK, traffic, permission or Data Safety gate promoted by this source reconciliation.
