## 0.2.1

- iOS SDK 0.4.2 (the Android SDK stays 0.5.0): in stripped release apps, native frames no longer get the
  name of a different function (often `main`). They are `<unknown>` until Upwatch resolves them with the
  uploaded dSYM. Crashes without a dSYM can therefore open new issues after the update.

## 0.2.0

- Android SDK 0.5.0 (the iOS SDK stays 0.4.1).
- Native crash reporting now uses `upwatch-ndk` 0.5.0; earlier versions stayed on 0.4.0 and missed its
  security fixes.

## 0.1.1

- Native Upwatch SDKs 0.4.1 (Android and iOS; protocol 1.4.1): recursive scrubbing, URL query
  strings stripped from free text and breadcrumbs, upload tokens only over https or to this machine.
- `tool/fetch_native_sdks.sh` downloads over https only, including redirects.

## 0.1.0

- First version: Dart errors (Flutter framework, uncaught, zones, isolates), handled errors and
  messages, navigation breadcrumbs, scope forwarding to the native Upwatch SDKs (Android 0.3, iOS 0.3).
