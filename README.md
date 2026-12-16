# Poco releases

Builds only. Source is private.

## What is here

- GitHub Releases: built Poco APKs (`android-v<version>`) and IPAs (`ios-v<version>`).
- `latest.json` and `latest.json.sig`: the signed Android update manifest.
- `altstore.json`: AltStore/SideStore source for iOS (created with the first IPA).
- `poco-update.pub.pem`: public Ed25519 key that verifies the manifest.
- `tools/`: `publish-android.sh`, `publish-ios.sh`, `verify-feed.sh`.

## How the Android app checks updates

The app fetches `https://raw.githubusercontent.com/sammyview80/poco-releases/main/latest.json` and `latest.json.sig`, then:

1. Verifies the Ed25519 signature (base64 of the raw 64-byte signature over the exact bytes of `latest.json`) with the pinned public key.
2. Requires `android.versionCode` to be greater than the installed one and `minSdk` to be satisfied.
3. Requires the download URL to start with `https://github.com/sammyview80/poco-releases/releases/download/`.
4. Downloads the APK and checks its size and SHA-256 against the manifest.
5. Hands it to Android's installer, which itself only accepts an update signed with the same key as the installed app.

## Manifest format

```json
{"schema":1,
 "android":{"versionCode":1000,"versionName":"0.1.0","minSdk":24,
   "url":"https://github.com/sammyview80/poco-releases/releases/download/android-v0.1.0/poco-0.1.0.apk",
   "sha256":"<64 hex>","size":123,"notes":"...","published":"2026-01-01T00:00:00Z"},
 "ios":{}}
```

The `ios` block is optional.

## Install by hand (Android)

Open the Releases page, download `poco-<version>.apk` from the newest `android-v*` release, and open it on the phone (allow installs from your browser or file manager when asked).

## iOS: how updates work

Free Apple accounts cannot use TestFlight or silent over-the-air updates. An AltStore or SideStore source gives update prompts and handles the 7-day re-signing. Add this source URL once in AltStore/SideStore:

`https://raw.githubusercontent.com/sammyview80/poco-releases/main/altstore.json`

This works only after the first IPA is published (`tools/publish-ios.sh <ipa> <version> "<notes>"`). Use `--dry-run` to preview the JSON without publishing.

## Publishing (maintainers)

`tools/publish-android.sh <signed.apk> "<notes>"` uploads the release asset first, then writes, signs, verifies and pushes the manifest. It refuses a non-increasing versionCode unless `--force`. `tools/verify-feed.sh` checks the live feed.
