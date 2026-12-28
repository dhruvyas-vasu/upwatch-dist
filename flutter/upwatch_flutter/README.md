# upwatch_flutter

Upwatch crash and error reporting for Flutter apps on Android and iOS. Status: in development,
version `0.3.0` (protocol 1.6), not published yet.

A thin layer over the native Upwatch SDKs: the Android SDK (`upwatch-android` 0.6.0) and the iOS SDK
(`upwatch-ios` 0.5.0) start before Flutter, catch native crashes (including the Flutter engine's),
track sessions, keep user, tags and breadcrumbs, and send everything. This package adds Dart errors
and forwards the Dart API to them. The Android and the iOS app report to one Upwatch project, with the
same DSN; Upwatch tells the OS from the SDK.

What it reports, on top of the native SDKs:

- **Flutter framework errors** (`FlutterError.onError`): errors while building, laying out or
  painting widgets and in gesture handlers. Mechanism `flutter_error`, unhandled.
- **Uncaught Dart errors** (`PlatformDispatcher.onError`), of guarded zones
  (`Upwatch.zoneErrorHandler`) and of other isolates (`Upwatch.watchIsolate`). Mechanism
  `dart_error`, unhandled.
- **Handled errors and messages**: `Upwatch.captureException`, `Upwatch.captureMessage`.
- **Causes and grouped errors**: the errors in a `ParallelWaitError`, what an `AsyncError` wraps, the
  Java stack trace of a `PlatformException`, and with `causeOf` the causes of the app's own exceptions.
- **Navigation breadcrumbs** and the current screen: `UpwatchNavigatorObserver`.

An unhandled Dart error does not end the app, so it counts as an error (the session is `errored`),
not as a crash.

One layout mistake makes Flutter report every widget around it ("RenderBox was not laid out"). Only the
first error becomes an event; the ones that follow from it leave one breadcrumb.

## Setup

Until the package is on pub.dev, it is released in the public `upwatch-dist` repository, with the
native SDKs as binaries (Android from its Maven repository, iOS bundled in the package):

```yaml
# pubspec.yaml
dependencies:
  upwatch_flutter:
    git:
      url: https://github.com/dhruvyas-vasu/upwatch-dist.git
      path: flutter/upwatch_flutter
      ref: upwatch_flutter-v0.3.0
```

1. Add the DSN, the same one for both OSes.

   Android, `android/app/src/main/AndroidManifest.xml`, inside `<application>`:

   ```xml
   <meta-data
       android:name="com.vasundharasolutions.upwatch.dsn"
       android:value="https://<key>@upwatch.vasundharasolutions.com/<project-id>" />
   ```

   iOS, `ios/Runner/Info.plist`:

   ```xml
   <key>UpwatchDSN</key>
   <string>https://<key>@upwatch.vasundharasolutions.com/<project-id></string>
   ```

   Optional keys: Android meta-data `com.vasundharasolutions.upwatch.environment`, `…debug`,
   `…sample_rate`, `…require_consent`; iOS `UpwatchEnvironment`, `UpwatchDebug`,
   `UpwatchSampleRate`, `UpwatchRequireConsent`. For the frames of native iOS crashes:
   `UpwatchInAppInclude` and `UpwatchInAppExclude`, arrays with names of binaries (`PayKit`) that are or
   are not the app's code; by default everything in the app bundle except known engines is.

2. Start the Dart side before `runApp`:

   ```dart
   import 'package:upwatch_flutter/upwatch_flutter.dart';

   Future<void> main() async {
     await Upwatch.init();
     runApp(MaterialApp(navigatorObservers: [UpwatchNavigatorObserver()], home: const HomePage()));
   }
   ```

On Android the SDK starts before `Application.onCreate`. On iOS it starts when the plugin registers
(when the Flutter engine starts); an app that wants crashes from before that calls
`UpwatchSDK.start` in its `AppDelegate`, and the plugin then only adds Flutter to it.

### Upwatch Gradle plugin (Android)

Only for apps with minified Kotlin/Java code or their own native libraries: it uploads the R8 mapping
and the native symbols. In a Flutter project add its repository to `pluginManagement` in
`android/settings.gradle.kts` like this. Do not use `exclusiveContent`: Flutter plugins bring
`buildscript` repositories of their own, which Gradle then refuses.

```kotlin
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
        maven("https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/maven") {
            content { includeGroup("com.vasundharasolutions.upwatch") }
        }
    }
}
```

The SDK itself needs no repository: this package adds it.

### Background isolates

`captureException`, `captureMessage`, breadcrumbs, tags and the rest of the API work in a background
isolate as soon as it can use platform channels. `Upwatch.init()` is not needed there: the isolate uses the
main isolate's in-app packages.

```dart
final token = RootIsolateToken.instance!;
await Isolate.run(() async {
  BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  try {
    importCatalog();
  } catch (error, stackTrace) {
    await Upwatch.captureException(error, stackTrace: stackTrace);
  }
});
```

Call `Upwatch.init(...)` in the isolate only to give it options of its own; `causeOf` is a function and is
not shared. No error hooks are installed there: uncaught errors of an isolate are reported with
`Upwatch.watchIsolate`. In the main isolate, calls before `Upwatch.init()` do nothing (debug builds say so once).

### Causes of your own exceptions

Dart has no common way to store the cause of an exception, so tell Upwatch how yours does it:

```dart
await Upwatch.init(
  causeOf: (error) => switch (error) {
    AppException(:final cause?, :final causeStack) => AsyncError(cause, causeStack), // with its stack trace
    DioException(:final error?) => error,
    _ => null,
  },
);
```

It is called again for each cause (at most 10 errors). Causes take part in grouping, so errors that get
a cause open new issues.

## API

| Dart | |
|---|---|
| `Upwatch.init({inAppPackages, inAppExcludes, captureFlutterErrors, captureUncaughtErrors, causeOf, debug})` | Connects to the native SDK and installs the hooks. `inAppPackages` defaults to the package of `main()` |
| `Upwatch.captureException(error, stackTrace:, level:)` | Handled error; returns the event id, once the event is stored on the device. Without `stackTrace` the caller's own is used |
| `Upwatch.captureMessage(message, level:)` | Message |
| `Upwatch.setUser`, `setTag`, `removeTag`, `setExtra`, `removeExtra`, `setContext`, `setScreen` | Scope of all following events, Dart and native |
| `Upwatch.addBreadcrumb(message, category:, type:, level:, data:)` | Breadcrumb |
| `Upwatch.setConsent(granted)` | With `require_consent` |
| `Upwatch.flush()`, `Upwatch.installId()` | |
| `Upwatch.zoneErrorHandler` | Error handler for `runZonedGuarded` |
| `Upwatch.watchIsolate(isolate)` | Report uncaught errors of a spawned isolate |
| `UpwatchNavigatorObserver` | Navigation breadcrumbs for named routes |

Values in extras, contexts, breadcrumbs and user data can be numbers, booleans, texts, lists and maps, up to
5 levels. Anything else is sent as text: `DateTime` as ISO 8601 in UTC, enums by name, byte lists as
`<12 bytes>`, other objects with `toString()`.

## Obfuscated and split-debug-info builds

With `--split-debug-info` (which `--obfuscate` needs) Dart stack traces have only addresses. The SDK
sends them with the build ID, and the backend names the frames with the build's symbol files. Upload
them after each release build, Android and iOS separately:

```bash
flutter build appbundle --obfuscate --split-debug-info=build/symbols/android \
  --extra-gen-snapshot-options=--save-obfuscation-map=build/symbols/android/map.json

UPWATCH_AUTH_TOKEN=uwt_… UPWATCH_DSN=https://… dart run upwatch_flutter:upload_symbols \
  --symbols=build/symbols/android --obfuscation-map=build/symbols/android/map.json
```

The obfuscation map restores class names such as `CartException`; without `--obfuscate` leave it out.

| Option | |
|---|---|
| `--symbols=<path>` | The `--split-debug-info` directory, or one `.symbols` file |
| `--obfuscation-map=<file>` | The map of the same build |
| `--dsn=<dsn>` | Default: `UPWATCH_DSN`, then `upwatch.dsn` in the properties file |
| `--properties=<file>` | A file with `upwatch.authToken` and `upwatch.dsn`, outside version control |
| `--release=<release>` | Default: `UPWATCH_RELEASE`. Shown in the panel |
| `--dry-run` | Only list the files |

The token never goes on the command line. The DSN must use `https`, except for this machine
(`UPWATCH_ALLOW_INSECURE_UPLOAD=1` overrides). "Already uploaded" is no failure: the Gradle plugin sends
`libapp.so`, which has the same build ID.

On iOS, upload the app's dSYMs with `upload-dsyms.sh` (see `upwatch-dist`) after this command: the Dart symbols
have more names than `App.framework.dSYM`, and the first file with an ID is kept.

## Development

The native SDKs are binary dependencies: this repository has no native SDK source and no protocol
submodule.

```bash
tool/fetch_native_sdks.sh          # released iOS SDK -> ios/upwatch_flutter/Frameworks (Android: Gradle downloads it)
flutter test                       # Dart unit tests
(cd example/android && ./gradlew :upwatch_flutter:testDebugUnitTest)   # Kotlin unit tests
tool/check_own_frames.sh           # captureException's own frame in an AOT build (macOS)
```

The native SDK version is the one in `android/build.gradle.kts`; Android resolves it from the Maven
repository in `upwatch-dist`. For unreleased native SDK changes, `tool/build_native_sdks.sh` builds
both from checkouts next to this one (`../upwatch-android`, `../upwatch-ios`; override with
`UPWATCH_ANDROID_DIR` / `UPWATCH_IOS_DIR`) and publishes Android to mavenLocal: set
`upwatch.maven.local=true` in `example/android/gradle.properties` to use it. `upwatch.maven.url`
selects another Maven repository.

Release: commit, then `tool/publish_dist.sh` copies the package (HEAD, with the iOS SDK) into an
`upwatch-dist` checkout next to this one; commit, tag `upwatch_flutter-v<version>` and push there.

End-to-end, against the mock server of a separate `upwatch-protocol` checkout:

```bash
python3 -I ../upwatch-protocol/mock-server/mock_ingest.py --port 8787
cd example
flutter test integration_test -d <emulator-or-simulator>
```

The example app's DSN points at that server (`10.0.2.2` from the Android emulator, `127.0.0.1` from
the iOS simulator). Its buttons trigger each kind of error; on Android they also run at launch:
`adb shell am start -n com.vasundharasolutions.upwatch.upwatch_flutter_example/.MainActivity --esal dart_entrypoint_args async_error`.

Bridge: `pigeon/messages.dart`; after changing it run `dart run pigeon --input pigeon/messages.dart`.
