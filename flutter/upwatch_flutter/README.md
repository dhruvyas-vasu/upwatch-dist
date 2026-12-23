# upwatch_flutter

Upwatch crash and error reporting for Flutter apps on Android and iOS. Status: in development,
version `0.2.1` (protocol 1.4), not published yet.

A thin layer over the native Upwatch SDKs: the Android SDK (`upwatch-android` 0.5.0) and the iOS SDK
(`upwatch-ios` 0.4.2) start before Flutter, catch native crashes (including the Flutter engine's),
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
- **Navigation breadcrumbs** and the current screen: `UpwatchNavigatorObserver`.

An unhandled Dart error does not end the app, so it counts as an error (the session is `errored`),
not as a crash.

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
      ref: upwatch_flutter-v0.2.1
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
   `UpwatchSampleRate`, `UpwatchRequireConsent`.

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

## API

| Dart | |
|---|---|
| `Upwatch.init({inAppPackages, inAppExcludes, captureFlutterErrors, captureUncaughtErrors, debug})` | Connects to the native SDK and installs the hooks. `inAppPackages` defaults to the package of `main()` |
| `Upwatch.captureException(error, stackTrace:, level:)` | Handled error; returns the event id |
| `Upwatch.captureMessage(message, level:)` | Message |
| `Upwatch.setUser`, `setTag`, `removeTag`, `setExtra`, `removeExtra`, `setContext`, `setScreen` | Scope of all following events, Dart and native |
| `Upwatch.addBreadcrumb(message, category:, type:, level:, data:)` | Breadcrumb |
| `Upwatch.setConsent(granted)` | With `require_consent` |
| `Upwatch.flush()`, `Upwatch.installId()` | |
| `Upwatch.zoneErrorHandler` | Error handler for `runZonedGuarded` |
| `Upwatch.watchIsolate(isolate)` | Report uncaught errors of a spawned isolate |
| `UpwatchNavigatorObserver` | Navigation breadcrumbs for named routes |

## Obfuscated and split-debug-info builds

With `--split-debug-info` (which `--obfuscate` needs) Dart stack traces have only addresses. The SDK
sends them with the build ID, and the backend names the frames with the symbol files from the
`--split-debug-info` directory: upload `app.android-arm64.symbols` (and the other ABIs) to the
native symbols endpoint, `app.ios-arm64.symbols` as a dSYM, and the `--save-obfuscation-map` file to
the Dart obfuscation map endpoint (protocol §9.4, §9.5). An upload command comes in a later version.

## Development

The native SDKs are binary dependencies: this repository has no native SDK source and no protocol
submodule.

```bash
tool/fetch_native_sdks.sh          # released iOS SDK -> ios/upwatch_flutter/Frameworks (Android: Gradle downloads it)
flutter test                       # Dart unit tests
(cd example/android && ./gradlew :upwatch_flutter:testDebugUnitTest)   # Kotlin unit tests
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
