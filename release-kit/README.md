# Release Kit v1 — TrailPath

**Candidate only · NOT STORE READY · zero verified PASS.**

Factory baseline: `riccardopinato/App-Factory-Core@24971bfc4913d4d9be399c138185fb089e30c970` (Golden Index v32). This repo declaration is based on source `74a5cf87d0be55900d9be318af53972643eebd32`, not a validated production build.

## Project-specific source inputs
- `README.md`
- `docs/PRIVACY.md`
- `docs/RELEASE_CHECKLIST.md`
- `android/app/src/main/AndroidManifest.xml`
- `android/app/build.gradle.kts`

## Scope and evidence boundary
User-invoked location recording uses foreground-service and location/notification permissions. Physical GPS, OEM background behavior, FGS declaration, signing, Store listing and Play distribution still require exact-artifact, device and Console evidence.

The 14 gate states are provisional declarations, not certification. A conditional NOT_APPLICABLE requires source/SDK/merged-manifest confirmation for the exact release. All ten common gates remain NOT_VERIFIED. Links are null rather than fabricated URLs. Repository-relative documents are evidence pointers, not legal/Store attestation. No user data, app implementation, build, signing, distribution or Play settings were changed.

Validate with the canonical Factory Core script: `python3 /path/to/App-Factory-Core/release-kit/v1/check_manifest.py release-kit/manifest.json`. Expected: structural validity and NOT READY. Before Store promotion recheck merged permissions/SDKs, public privacy/support/deletion destinations, physical behavior, exact signed artifact, Data Safety and Play Console.

## Policy preparation — 09/12/2026

- [Data Safety + GPS/FGS source mapping](../docs/PLAY_DATA_SAFETY_INPUTS.md)
- [Google Play listing draft IT/EN](../docs/PLAY_LISTING_DRAFT.md)

Nessuna autodichiarazione equivale a prova: privacy HTTPS/in-app, merged manifest, video FGS, device GPS e AAB firmato restano NOT_VERIFIED. Le proposte cloud/Plus in PR separate non fanno parte di questa release.
