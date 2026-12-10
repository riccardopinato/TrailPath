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
