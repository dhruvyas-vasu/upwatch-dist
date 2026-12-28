## 0.3.0

- Native Upwatch SDKs: Android 0.6.0, iOS 0.5.0 (protocol 1.6).
- `dart run upwatch_flutter:upload_symbols` uploads Dart symbols and obfuscation maps.
- Values the platform channel cannot encode (`DateTime`, enums, `Duration`, `Uri`, sets, own classes, maps with
  other keys) are sent as text; before, they removed the whole context, extra, breadcrumb or user.
- Causes and grouped errors are sent: `ParallelWaitError`, `AsyncError`, the Java stack trace of a
  `PlatformException`, and the causes named by the new option `Upwatch.init(causeOf:)`. The message of a
  `PlatformException` no longer repeats the Java stack trace.
- The API works in background isolates after `BackgroundIsolateBinaryMessenger.ensureInitialized`, without
  `Upwatch.init()`. Debug builds say once when a call comes before `init`.
- The errors Flutter reports after a broken layout ("RenderBox was not laid out") are no longer events of
  their own.
- `captureException` without `stackTrace` starts with the caller's frame, not with this package's. Such errors
  can open new issues after the update.
- `inAppExcludes` also applies to frames the backend names (`--split-debug-info` builds).
- A stack trace nobody can read is kept as text in the extra `unparsed_stack_trace`.
- iOS: `UpwatchInAppInclude` and `UpwatchInAppExclude` in Info.plist for native crash frames. An error captured
  with `await` is stored before the future completes.
- README: Gradle setup that works in Flutter projects.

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
