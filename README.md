# Upwatch SDK releases

Upwatch reports crashes, errors, ANRs and app hangs, and tracks release health (crash-free sessions
and users) for mobile apps. This repository holds the binary releases of the Upwatch SDKs until they
are published to Maven Central, CocoaPods / Swift Package Manager registries, pub.dev and npm. The
SDK source is not here. **Nothing needs a login**: every file is served over plain HTTPS.

| Platform | Package | Version | Minimum |
|---|---|---|---|
| [Android](#android) | `com.vasundharasolutions.upwatch:upwatch-android` (+ Gradle plugin `0.3.0`) | `0.6.0` | minSdk 21 |
| [iOS](#ios) | `Upwatch` (Swift Package Manager / CocoaPods) | `0.5.0` | iOS 13 |
| [Flutter](#flutter) | `upwatch_flutter` | `0.3.0` | Flutter 3.3, Dart 3.14, Android minSdk 24, iOS 15 |
| [React Native](#react-native) | `@upwatch/react-native` | `0.4.0` | React Native 0.82 with the new architecture, Android minSdk 24 |

Contents:

- [Before you start](#before-you-start): project, DSN, upload tokens, staging and production
- [Android](#android)
- [iOS](#ios)
- [Flutter](#flutter)
- [React Native](#react-native) (React Native CLI and Expo)
- [Check that it works](#check-that-it-works)
- [Troubleshooting](#troubleshooting)
- [What is in this repository](#what-is-in-this-repository)
- [Release (maintainers)](#release-maintainers)

---

## Before you start

### One project per app

Create one project for your app in the Upwatch panel. It has one DSN:

```
https://<public-key>@upwatch.vasundharasolutions.com/<project-id>
```

Use the same DSN in the Android app and in the iOS app, whether they are native, Flutter or React
Native. Every SDK reports its OS, so the panel keeps Android and iOS issues and crash-free rates apart.
The DSN is not a secret: it only allows sending events, and it ships inside the app.

If you set your app up earlier with one project per OS, it keeps working; you don't have to change
anything.

### Upload tokens (for readable stack traces)

Release builds are minified (Android R8, JavaScript bundles) or stripped (iOS, native libraries). To
turn their stack traces back into function names, files and lines, the build uploads debug files to
Upwatch. Uploads need an **upload token** (`uwt_…`) created in the Upwatch panel, with the scopes
for what you upload:

| Platform | What is uploaded | Scope |
|---|---|---|
| Android | R8 / ProGuard mapping | `mappings:write` |
| Android | Native libraries (`.so`) with symbols | `native_symbols:write` |
| iOS | dSYMs | `dsyms:write` |
| React Native | JavaScript source maps | `sourcemaps:write` |

The upload token **is a secret**. Keep it in your CI's secret store or in your user-level
`~/.gradle/gradle.properties`, and pass it as the `UPWATCH_AUTH_TOKEN` environment variable. Never
commit it. A failed or skipped upload never fails the build unless you ask for that (see each
platform); the events still arrive, only with unresolved frames until the files are uploaded.

### Releases and environments

Every event carries a **release** (by default `<application id or bundle id>@<version>+<build>`) and
an **environment** (`production`, `staging`, …). Uploaded debug files are matched to events by
release and debug ID, so upload them from the same build you ship.

### Staging and production

Use the same project and DSN for all builds, and set the **environment** in your staging build. In the
panel you can then filter by it. Without a setting, the SDK sends:

| | `development` | `production` |
|---|---|---|
| Android | Debuggable builds | All other builds |
| iOS | Simulator and development-signed builds | All other builds, **including TestFlight and ad hoc** |

So a staging build that testers install reports as `production` until you set its environment. Names can
have letters, digits, `_`, `.` and `-`, up to 64 characters.

**Android, and the Android side of Flutter and React Native**: with a `staging` product flavor (or build
type), add `app/src/staging/AndroidManifest.xml` (`android/app/src/staging/…` in Flutter and React
Native). Gradle merges it into staging builds only. Don't also set the key in the main manifest: two
different values can fail the build.

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application>
        <meta-data android:name="com.vasundharasolutions.upwatch.environment" android:value="staging" />
    </application>
</manifest>
```

If you start the SDK in code, set `options.environment` there instead, for example from
`BuildConfig.FLAVOR`.

**iOS**: in the staging build configuration, add `STAGING` to "Active Compilation Conditions", and where
you start the SDK:

```swift
#if STAGING
options.environment = "staging"
#endif
```

**iOS side of Flutter and React Native**: add this to `Info.plist`, and define the build setting
`UPWATCH_ENVIRONMENT = staging` in the staging build configuration only. Where it is not defined, the
value is empty and the default applies.

```xml
<key>UpwatchEnvironment</key>
<string>$(UPWATCH_ENVIRONMENT)</string>
```

**Expo**: set the plugin's `environment` option from an environment variable in `app.config.js`, for
example `environment: process.env.UPWATCH_ENVIRONMENT`.

Also give staging its own application ID / bundle ID (such as `com.example.app.staging`), so that its
releases are not mixed with the production ones.

Staging and production share issues: a crash that staging already reported is not a new issue when it
reaches production, and a staging crash can reopen a resolved one. If you don't want that, create a
second project for staging, and use its DSN in the staging build **and** for that build's uploads. The
Android Gradle plugin has one `dsn` for all variants, so build staging and production in separate Gradle
runs, each with its own DSN.

---

## Android

Requirements: Android Gradle Plugin with Kotlin DSL or Groovy, minSdk 21.

### 1. Add the repository

In `settings.gradle.kts`, add the Upwatch Maven repository for plugins and for dependencies.
`exclusiveContent` makes Gradle fetch Upwatch artifacts only from this repository, and nothing else
from it:

```kotlin
pluginManagement {
    repositories {
        gradlePluginPortal()
        google()
        mavenCentral()
        exclusiveContent {
            forRepository { maven("https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/maven") }
            filter { includeGroup("com.vasundharasolutions.upwatch") }
        }
    }
}

dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        exclusiveContent {
            forRepository { maven("https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/maven") }
            filter { includeGroup("com.vasundharasolutions.upwatch") }
        }
    }
}
```

<details>
<summary>Groovy (<code>settings.gradle</code>)</summary>

```groovy
pluginManagement {
    repositories {
        gradlePluginPortal()
        google()
        mavenCentral()
        exclusiveContent {
            forRepository { maven { url "https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/maven" } }
            filter { includeGroup "com.vasundharasolutions.upwatch" }
        }
    }
}

dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        exclusiveContent {
            forRepository { maven { url "https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/maven" } }
            filter { includeGroup "com.vasundharasolutions.upwatch" }
        }
    }
}
```

</details>

**Flutter and React Native projects:** use the blocks under [Flutter](#upwatch-gradle-plugin-android) and
[React Native](#r8-mapping-and-native-symbols-android) instead; `exclusiveContent` breaks Flutter builds.

### 2. Add the SDK and the Gradle plugin

In `app/build.gradle.kts`:

```kotlin
plugins {
    id("com.android.application")
    id("com.vasundharasolutions.upwatch") version "0.3.0"
}

dependencies {
    implementation("com.vasundharasolutions.upwatch:upwatch-android:0.6.0")

    // Optional:
    implementation("com.vasundharasolutions.upwatch:upwatch-okhttp:0.6.0") // HTTP breadcrumbs for OkHttp
    implementation("com.vasundharasolutions.upwatch:upwatch-ndk:0.6.0")    // native (C/C++) crashes
}

upwatch {
    dsn.set("https://<public-key>@upwatch.vasundharasolutions.com/<project-id>")
}
```

| Module | Use it for |
|---|---|
| `upwatch-android` | Required. Crashes, ANRs, sessions, breadcrumbs, device context (pulls in `upwatch-core`) |
| `upwatch-okhttp` | An OkHttp interceptor that records each request as a breadcrumb |
| `upwatch-ndk` | Crashes in C/C++ code (your `.so` files or third-party ones), ~30 KB per ABI |

The Gradle plugin is only needed for minified builds (`isMinifyEnabled = true`) and for apps with
native code, but it is harmless otherwise. It writes a build ID into the APK and uploads the R8
mapping and the unstripped `.so` files after each release build. Its options (defaults shown):

```kotlin
upwatch {
    dsn.set("https://…")                       // required: the same DSN as the app
    authToken.set(…)                           // default: UPWATCH_AUTH_TOKEN env var or the upwatch.authToken Gradle property
    uploadMapping.set(true)                    // upload R8 mappings of minified variants
    uploadNativeSymbols.set(true)              // upload .so symbols (apps with native code)
    uploadNativeSymbolsForDebug.set(false)     // also for the debug build type
    ignoredVariants.set(setOf("debug"))        // variants to skip (default: none)
    failOnUploadError.set(false)               // true = fail the build when an upload fails
}
```

Give the build the token, for example on CI:

```bash
UPWATCH_AUTH_TOKEN=uwt_… ./gradlew assembleRelease
```

or locally in `~/.gradle/gradle.properties` (not the project's `gradle.properties`):

```properties
upwatch.authToken=uwt_…
```

### 3. Start the SDK

**Option A: from the manifest** (recommended; the SDK starts before `Application.onCreate`, so it
also catches crashes there). In `app/src/main/AndroidManifest.xml`, inside `<application>`:

```xml
<meta-data
    android:name="com.vasundharasolutions.upwatch.dsn"
    android:value="https://<public-key>@upwatch.vasundharasolutions.com/<project-id>" />

<!-- Optional -->
<meta-data android:name="com.vasundharasolutions.upwatch.sample_rate" android:value="1.0" />
<meta-data android:name="com.vasundharasolutions.upwatch.require_consent" android:value="false" />
<meta-data android:name="com.vasundharasolutions.upwatch.debug" android:value="false" />
```

The environment is set the same way, but only in the manifest of the builds that need it: see
[Staging and production](#staging-and-production).

**Option B: in code**, when you need callbacks such as `beforeSend` or values known only at run
time:

```kotlin
import com.vasundharasolutions.upwatch.android.UpwatchAndroid

class App : Application() {
    override fun onCreate() {
        super.onCreate()
        UpwatchAndroid.init(this) { options ->
            options.dsn = "https://<public-key>@upwatch.vasundharasolutions.com/<project-id>"
            // options.environment = "staging"     // default: development in debuggable builds, else production
            options.sampleRate = 1.0               // share of error events sent (0.0–1.0); crashes are always sent
            options.requireConsent = false         // true = send nothing until Upwatch.setConsent(true)
            options.debug = false                  // SDK diagnostics in Logcat
            options.beforeSend = BeforeSendCallback { event, hint ->
                event                              // change the event, or return null to drop it
            }
        }
    }
}
```

If the manifest also has a DSN, turn its automatic start off:

```xml
<meta-data android:name="com.vasundharasolutions.upwatch.auto_init" android:value="false" />
```

Release health and ANR options (defaults shown):

```kotlin
options.enableSessions = true            // release health; the release is taken from the app version
options.sessionTimeoutMillis = 30_000    // time in the background that ends a session
options.enableAnr = true
options.anrTimeoutMillis = 5_000         // in-process watchdog (Android 10 and lower)
options.anrWatchdogOnAllVersions = false // also run the watchdog on Android 11+
options.enableAppExitInfo = true         // Android 11+: how the previous run ended
options.enableNdk = true                 // when upwatch-ndk is on the classpath
```

### 4. Use the API

Everything below is optional: crashes, ANRs and sessions are collected without any code.

```kotlin
import com.vasundharasolutions.upwatch.Upwatch

try {
    checkout()
} catch (e: Exception) {
    Upwatch.captureException(e)                              // a handled error
}

Upwatch.captureMessage("Checkout retried", Level.WARNING)    // a message
Upwatch.setUser(User(id = "42"))                             // sent exactly as set; null clears it
Upwatch.setTag("flavor", "play")                             // searchable key/value
Upwatch.setExtra("cart_items", 3)                            // extra data on following events
Upwatch.setContext("cart", mapOf("items" to 3))
Upwatch.addBreadcrumb("Applied coupon", "checkout")          // message, category
Upwatch.setFingerprint(listOf("{{ default }}", "eu"))        // custom grouping
Upwatch.setConsent(true)                                     // with requireConsent = true
Upwatch.flush(2000)                                          // wait up to 2 s for sending; not on the main thread
```

OkHttp breadcrumbs (with `upwatch-okhttp`):

```kotlin
val client = OkHttpClient.Builder()
    .addInterceptor(UpwatchOkHttpInterceptor())
    .build()
```

### What the Android SDK collects automatically

- **Crashes**: uncaught exceptions with every thread's stack, stored at crash time and sent on the
  next launch.
- **ANRs**: Android 11+ from the system on the next launch; older versions by a watchdog (main thread
  blocked 5 s in the foreground).
- **How the previous run ended** (Android 11+): low-memory kills while visible, excessive resource
  use, crashes the SDK could not catch.
- **Native crashes** with `upwatch-ndk` (SIGSEGV, SIGABRT, SIGBUS, SIGFPE, SIGILL, SIGTRAP, SIGSYS).
- **Sessions**: one per foreground visit, ending `exited`, `crashed` or `abnormal`. Since 0.6.0 a crash while
  the user opens the app counts too, so expect a lower crash-free rate for versions with such crashes.
- **Events that cannot be sent** wait on the device and go out when the network is back.
- **Breadcrumbs**: activities, fragments, foreground/background, taps (view id and class, never
  text), low memory, orientation, connectivity, HTTP (OkHttp interceptor).
- **Context**: device model, OS, memory, storage, battery, screen, locale, network type, app version.

No IP address, advertising ID, accounts, location or user input. Values that look like secrets
(keys such as `password`, `token`, `auth`; bearer tokens, JWTs, card numbers) are replaced with
`[Filtered]` before sending.

---

## iOS

Requirements: iOS 13, Xcode 15 or later.

### 1. Add the SDK

**Swift Package Manager** (Xcode): File › Add Package Dependencies…, enter

```
https://github.com/dhruvyas-vasu/upwatch-dist.git
```

choose "Up to Next Major Version" from `0.5.0`, and add the product **Upwatch** to your app target.

In a `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/dhruvyas-vasu/upwatch-dist.git", from: "0.5.0"),
],
targets: [
    .target(name: "MyApp", dependencies: [.product(name: "Upwatch", package: "upwatch-dist")]),
]
```

**CocoaPods**, in the `Podfile`:

```ruby
pod 'Upwatch', :podspec => 'https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.5.0/Upwatch.podspec'
```

then `pod install`. The version is in the URL: change it to upgrade.

### 2. Start the SDK

Start it as early as possible, in `application(_:didFinishLaunchingWithOptions:)`:

```swift
import Upwatch

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UpwatchSDK.start { options in
            options.dsn = "https://<public-key>@upwatch.vasundharasolutions.com/<project-id>"
            // options.environment = "staging"
            // options.debug = true
        }
        return true
    }
}
```

SwiftUI app without an `AppDelegate`:

```swift
import SwiftUI
import Upwatch

@main
struct MyApp: App {
    init() {
        UpwatchSDK.start { options in
            options.dsn = "https://<public-key>@upwatch.vasundharasolutions.com/<project-id>"
        }
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
```

Objective-C:

```objc
@import Upwatch;

[Upwatch startWithConfigureOptions:^(UWOptions *options) {
    options.dsn = @"https://<public-key>@upwatch.vasundharasolutions.com/<project-id>";
}];
```

Defaults: release `<bundle id>@<version>+<build>`, dist = build number, environment `development` on
the simulator and in development-signed builds, `production` otherwise.

Options worth knowing:

| Option | |
|---|---|
| `environment`, `release`, `dist` | Override the defaults above |
| `sampleRate` | Share of non-fatal events sent (`0`–`1`); crashes are always sent |
| `requireConsent` | Send nothing until `UpwatchSDK.setConsent(true)` |
| `beforeSend`, `beforeBreadcrumb` | Change or drop an event / breadcrumb before it is stored |
| `inAppInclude` | Names of your own embedded frameworks, so their frames count as your code |
| `enableAutoSessionTracking`, `sessionTimeout` | Release health (on; 30 s in the background ends a session) |
| `enableAppHangTracking` | Main thread blocked 2 s or more in the foreground (on) |
| `enableWatchdogTerminationTracking` | System kills for watchdog timeouts or memory, reported on the next launch (on) |
| `enableCrashHandler` | The crash handler itself (on) |
| `disabledIntegrations` | Turn off single integrations: `crash_handler`, `app_lifecycle`, `view_controller_lifecycle`, `user_interaction`, `system_events`, `network_breadcrumbs`, `sessions`, `app_hang`, `watchdog_termination` |
| `debug` | SDK diagnostics in the console |

### 3. Use the API

Every method is safe to call before `start` and never throws.

```swift
do {
    try checkout()
} catch {
    UpwatchSDK.capture(error: error)                       // a handled error, with the caller's stack
}

UpwatchSDK.capture(exception: exception)                   // an NSException you caught
UpwatchSDK.capture(message: "Checkout retried", level: .warning)
UpwatchSDK.setUser(User(id: "48151623"))                   // sent as set; nothing collected automatically
UpwatchSDK.setTag("visa", forKey: "payment")
UpwatchSDK.setExtra(3, forKey: "cart_items")
UpwatchSDK.setContext(["plan": "pro"], forKey: "account")
UpwatchSDK.addBreadcrumb(message: "Applied coupon", category: "checkout")
UpwatchSDK.setFingerprint(["{{ default }}", "payment"])    // custom grouping
UpwatchSDK.setConsent(true)                                // with options.requireConsent
UpwatchSDK.flush(timeout: 5)
UpwatchSDK.close()
```

### 4. Upload dSYMs

iOS stack traces are sent as addresses; the backend turns them into function, file and line with
your app's dSYMs. Upload them from every build you ship (Release / Archive):

1. Make sure the build produces dSYMs: `DEBUG_INFORMATION_FORMAT = dwarf-with-dsym` (the Release
   default).
2. Save the upload script in your project (from the folder that holds your `.xcodeproj`) and commit
   it:

   ```bash
   mkdir -p scripts
   curl -fsSL -o scripts/upload-dsyms.sh https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/upload-dsyms.sh
   chmod +x scripts/upload-dsyms.sh
   ```

   It needs only tools that come with macOS and Xcode. Run the same
   commands again to update it.
3. In your app target, add a **Run Script** build phase after "Embed Frameworks":

   ```sh
   export UPWATCH_DSN="https://<public-key>@upwatch.vasundharasolutions.com/<project-id>"
   # UPWATCH_AUTH_TOKEN (uwt_…, scope dsyms:write) comes from the CI environment; never commit it.
   "${SRCROOT}/scripts/upload-dsyms.sh"
   ```

   - Input Files: `${DWARF_DSYM_FOLDER_PATH}/${DWARF_DSYM_FILE_NAME}/Contents/Resources/DWARF/${EXECUTABLE_NAME}`
     (so Xcode runs the phase after the dSYM is written).
   - If user script sandboxing is on (`ENABLE_USER_SCRIPT_SANDBOXING`), set it to `NO` for the app
     target or declare the dSYM folder as an input.
   - Uncheck "Show environment variables in build log", so the token is not printed.

To upload the dSYMs of an archive by hand (for example after exporting from Xcode Organizer):

```bash
UPWATCH_DSN="https://…" UPWATCH_AUTH_TOKEN=uwt_… ./scripts/upload-dsyms.sh MyApp.xcarchive/dSYMs
```

The script uploads each architecture once and skips files the server already has. Failures are
build warnings, unless `UPWATCH_FAIL_ON_ERROR=1`. `UPWATCH_SKIP=1` skips it; `UPWATCH_RELEASE`
overrides the release name.

### What the iOS SDK collects automatically

- **Crashes**: fatal signals (SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGTRAP, SIGFPE, SIGSYS, SIGPIPE),
  uncaught `NSException`s and C++ exceptions; written at crash time, sent on the next launch.
- **App hangs**: main thread blocked 2 s or more in the foreground, also while the app starts.
- **Watchdog terminations**: the system ended the app while it was active (watchdog timeout or
  memory), reported on the next launch.
- **Sessions**: one per foreground period, ending `exited`, `crashed` or `abnormal`. Since 0.5.0 a crash while
  the user opens the app counts too, so expect a lower crash-free rate for versions with such crashes.
- **Events that cannot be sent** wait on the device and go out when the network is back.
- **Breadcrumbs**: foreground/background, screens (`viewDidAppear`), control actions (never text),
  `URLSession` requests (method, URL without query, status, duration), memory warnings,
  orientation, connectivity.
- **Context**: device model, OS, app version and build, memory, screen, locale.

The SDK includes a `PrivacyInfo.xcprivacy` (crash and diagnostic data, not linked to the user, not
used for tracking) and uses none of Apple's "required reason" APIs.

> **Crash reporting is off while the debugger is attached**, because the debugger catches the crash
> first. To test it, start the app from the home screen (or stop it in Xcode and relaunch it on the
> simulator), not with Xcode's Run.

---

## Flutter

Requirements: Flutter 3.3 or later (Dart 3.14), Android minSdk 24, iOS 15. The package bundles the
native SDKs: the iOS SDK is inside the package, and the Android SDK comes from this repository's
Maven folder, which the package adds to your Gradle build by itself.

Android and iOS report to the same Upwatch project, with the same DSN.

### 1. Add the package

In `pubspec.yaml`:

```yaml
dependencies:
  upwatch_flutter:
    git:
      url: https://github.com/dhruvyas-vasu/upwatch-dist.git
      path: flutter/upwatch_flutter
      ref: upwatch_flutter-v0.3.0
```

then `flutter pub get`, and on iOS `cd ios && pod install`. Always pin `ref` to a
`upwatch_flutter-v<version>` tag, not to `main`.

### 2. Add the DSN

The same DSN goes in both apps. Android, `android/app/src/main/AndroidManifest.xml`, inside `<application>`:

```xml
<meta-data
    android:name="com.vasundharasolutions.upwatch.dsn"
    android:value="https://<public-key>@upwatch.vasundharasolutions.com/<project-id>" />
```

iOS, `ios/Runner/Info.plist`:

```xml
<key>UpwatchDSN</key>
<string>https://<public-key>@upwatch.vasundharasolutions.com/<project-id></string>
```

Optional settings:

| Android meta-data | iOS `Info.plist` key | |
|---|---|---|
| `com.vasundharasolutions.upwatch.environment` | `UpwatchEnvironment` | e.g. `staging`; see [Staging and production](#staging-and-production) |
| `com.vasundharasolutions.upwatch.sample_rate` | `UpwatchSampleRate` | Share of error events sent, `0`–`1` |
| `com.vasundharasolutions.upwatch.require_consent` | `UpwatchRequireConsent` | Send nothing until `setConsent(true)` |
| `com.vasundharasolutions.upwatch.debug` | `UpwatchDebug` | SDK diagnostics in the device log |
| – | `UpwatchInAppInclude`, `UpwatchInAppExclude` | Arrays with names of binaries whose native frames are / are not your code |

The native SDKs start with the app (on Android before `Application.onCreate`, on iOS when the
Flutter engine starts) and catch native crashes, including the Flutter engine's, ANRs and app hangs.

### 3. Start the Dart side

Call `Upwatch.init()` before `runApp`, and add the navigator observer for screen breadcrumbs:

```dart
import 'package:flutter/material.dart';
import 'package:upwatch_flutter/upwatch_flutter.dart';

Future<void> main() async {
  await Upwatch.init();
  runApp(
    MaterialApp(
      navigatorObservers: [UpwatchNavigatorObserver()],
      home: const HomePage(),
    ),
  );
}
```

`init()` hooks `FlutterError.onError` (errors while building, laying out and painting widgets) and
`PlatformDispatcher.onError` (uncaught asynchronous errors). Its options:

| Option | Default | |
|---|---|---|
| `inAppPackages` | the package of `main()` | Your own Dart packages (frames from them count as your code) |
| `inAppExcludes` | `[]` | Packages that are never your code |
| `captureFlutterErrors` | `true` | Report `FlutterError.onError` errors |
| `captureUncaughtErrors` | `true` | Report `PlatformDispatcher.onError` errors |
| `causeOf` | none | Names the cause of your own exceptions, see [below](#causes-of-your-own-exceptions) |
| `debug` | `false` | Log what the package does |

If your app uses `runZonedGuarded`, pass the Upwatch handler:

```dart
void main() {
  runZonedGuarded(() async {
    await Upwatch.init();
    runApp(const MyApp());
  }, Upwatch.zoneErrorHandler);
}
```

Errors of isolates you spawn:

```dart
final isolate = await Isolate.spawn(work, message);
Upwatch.watchIsolate(isolate, name: 'worker');
```

An uncaught Dart error does not end the app, so it counts as an error (the session is `errored`),
not as a crash.

### 4. Use the API

```dart
try {
  await checkout();
} catch (error, stackTrace) {
  await Upwatch.captureException(error, stackTrace: stackTrace);   // returns the event id
}

await Upwatch.captureMessage('Checkout retried', level: UpwatchLevel.warning);
await Upwatch.setUser(const UpwatchUser(id: '42'));               // null clears it
await Upwatch.setTag('flavor', 'play');
await Upwatch.setExtra('cart_items', 3);
await Upwatch.setContext('cart', {'items': 3});
await Upwatch.addBreadcrumb('Applied coupon', category: 'checkout');
await Upwatch.setConsent(true);                                   // with require_consent
await Upwatch.flush();
```

User, tags, extras, contexts and breadcrumbs set from Dart also apply to native crashes.

| Dart | |
|---|---|
| `captureException(error, {stackTrace, level})` | Handled error; returns the event id |
| `captureMessage(message, {level})` | Message (default `UpwatchLevel.info`) |
| `setUser(UpwatchUser?)` | `UpwatchUser(id:, email:, username:, data:)` |
| `setTag` / `removeTag`, `setExtra` / `removeExtra`, `setContext`, `setScreen` | Scope of all following events, Dart and native |
| `addBreadcrumb(message, {category, type, level, data})` | Breadcrumb |
| `setConsent(granted)` | With `require_consent` |
| `flush({timeout})`, `installId()`, `isEnabled` | |
| `zoneErrorHandler`, `watchIsolate(isolate, {name})` | Zones and isolates |
| `UpwatchNavigatorObserver` | Navigation breadcrumbs and the current screen (named routes) |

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

Then add the plugin as in [Android step 2](#2-add-the-sdk-and-the-gradle-plugin), without the SDK
dependencies. The SDK itself needs no repository: the package adds it.

### Crashes before Flutter starts (iOS)

On iOS the native SDK starts when the Flutter engine starts. To also catch crashes before that,
start it yourself in `ios/Runner/AppDelegate.swift`; the plugin then only adds Flutter to it:

```swift
import Upwatch

UpwatchSDK.start { options in
    options.dsn = "https://<public-key>@upwatch.vasundharasolutions.com/<project-id>"
}
```

### Obfuscated builds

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

On iOS, upload the app's dSYMs as described for [iOS](#4-upload-dsyms) after this command: the Dart symbols
have more names than `App.framework.dSYM`, and the first file with an ID is kept.

---

## React Native

Requirements: React Native 0.82 or later with the **new architecture** (the default since 0.76; the
old architecture is not supported), Android minSdk 24, iOS: React Native's minimum. Works with the
React Native CLI and with Expo (development builds / EAS, not Expo Go). The package bundles the
native SDKs: the iOS SDK is inside the package, and the Android SDK comes from this repository's
Maven folder, which the package adds to your Gradle build by itself.

Android and iOS report to the same Upwatch project, with the same DSN.

### 1. Install the package

```bash
npm install https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/npm/upwatch-react-native-0.4.0.tgz
```

or `yarn add <same URL>`. The version is in the file name: install another tarball from `npm/` to
upgrade. Then follow **either** the Expo **or** the React Native CLI steps.

### 2a. Expo

Add the config plugin to `app.json` (or `app.config.js`):

```json
{
  "expo": {
    "plugins": [
      ["@upwatch/react-native", {
        "dsn": "https://<public-key>@upwatch.vasundharasolutions.com/<project-id>"
      }]
    ]
  }
}
```

| Option | |
|---|---|
| `dsn` | The project's DSN, for both OSes |
| `androidDsn`, `iosDsn` | DSN of one OS instead of `dsn`, for apps with one project per OS |
| `environment` | `environment` of every event; see [Staging and production](#staging-and-production) for the default |
| `sampleRate` | Share of error events sent, `0`–`1` |
| `requireConsent` | Send nothing until `setConsent(true)` |
| `debug` | SDK diagnostics in the device log |
| `uploadSourceMaps` | Add the source map upload to Android and iOS release builds (default `true`) |

The plugin writes these values into `AndroidManifest.xml` and `Info.plist` and adds the source map
upload steps to both builds. Set them only through the plugin: it removes keys of options you leave
out.

In `metro.config.js`, add a debug ID to the bundle:

```js
const { getDefaultConfig } = require('expo/metro-config');
const { withUpwatchConfig } = require('@upwatch/react-native/metro');

module.exports = withUpwatchConfig(getDefaultConfig(__dirname));
```

Then `npx expo prebuild` (or build with EAS). Set `UPWATCH_AUTH_TOKEN` (scope `sourcemaps:write`)
as an EAS secret or in your CI environment to upload source maps.

### 2b. React Native CLI

1. Add the DSN, the same one for both OSes.

   Android, `android/app/src/main/AndroidManifest.xml`, inside `<application>`:

   ```xml
   <meta-data
       android:name="com.vasundharasolutions.upwatch.dsn"
       android:value="https://<public-key>@upwatch.vasundharasolutions.com/<project-id>" />
   ```

   iOS, `ios/<App>/Info.plist`:

   ```xml
   <key>UpwatchDSN</key>
   <string>https://<public-key>@upwatch.vasundharasolutions.com/<project-id></string>
   ```

   The optional keys are the same as for Flutter: Android meta-data
   `com.vasundharasolutions.upwatch.environment`, `…sample_rate`, `…require_consent`, `…debug`;
   iOS `UpwatchEnvironment`, `UpwatchSampleRate`, `UpwatchRequireConsent`, `UpwatchDebug`.

2. Add a debug ID to the bundle in `metro.config.js`:

   ```js
   const { getDefaultConfig, mergeConfig } = require('@react-native/metro-config');
   const { withUpwatchConfig } = require('@upwatch/react-native/metro');

   module.exports = withUpwatchConfig(mergeConfig(getDefaultConfig(__dirname), {}));
   ```

3. Add the source map upload to the builds ([Source maps](#source-maps) below).

4. `cd ios && pod install`.

### 3. Start the JavaScript side

Make this the **first line** of `index.js` (Expo Router: of the file that `main` in `package.json` names):

```js
// index.js
import '@upwatch/react-native/init';
import { AppRegistry } from 'react-native';
import App from './App';
import { name as appName } from './app.json';

AppRegistry.registerComponent(appName, () => App);
```

It has to be an import, not a call: Babel moves every `import` to the top of the file, so an `Upwatch.init()`
above them would run after `App` has loaded, and errors while it loads would be missed. An import sorter must
not move the line. To change options, call `Upwatch.init({ … })` anywhere later; it changes only the options
it is given. Apps that already call `Upwatch.init()` keep working.

Wrap your app in the error boundary to report render errors with React's component stack:

```tsx
import { Text } from 'react-native';
import * as Upwatch from '@upwatch/react-native';

export default function App() {
  return (
    <Upwatch.UpwatchErrorBoundary fallback={<Text>Something went wrong</Text>}>
      <Root />
    </Upwatch.UpwatchErrorBoundary>
  );
}
```

`fallback` can also be a function, `({ error, reset }) => element`, to offer a retry.

Screen breadcrumbs and the current screen with React Navigation:

```tsx
import { NavigationContainer, createNavigationContainerRef } from '@react-navigation/native';
import * as Upwatch from '@upwatch/react-native';

const navigationRef = createNavigationContainerRef();

export default function App() {
  return (
    <NavigationContainer ref={navigationRef} onReady={() => Upwatch.trackNavigation(navigationRef)}>
      {/* … */}
    </NavigationContainer>
  );
}
```

With Expo Router, in `app/_layout.tsx`:

```tsx
import { useEffect } from 'react';
import { Stack, useNavigationContainerRef } from 'expo-router';
import * as Upwatch from '@upwatch/react-native';

export default function RootLayout() {
  const ref = useNavigationContainerRef();
  useEffect(() => Upwatch.trackNavigation(ref), [ref]);
  return <Stack />;
}
```

`init()` options (all `true` unless noted):

| Option | |
|---|---|
| `captureUnhandledErrors` | React Native's global error handler (fatal and non-fatal errors) |
| `captureUnhandledRejections` | Unhandled promise rejections (Hermes) |
| `captureJsHangs` | A JavaScript thread that does not react for 5 seconds in the foreground |
| `consoleBreadcrumbs` | `console.warn` / `console.error` as breadcrumbs |
| `httpBreadcrumbs` | `fetch` / `XMLHttpRequest` as breadcrumbs (no query strings, bodies or headers) |
| `symbolicateInDev` | In development builds, resolve frames to source files through Metro before sending |
| `inAppExclude` | Source path prefixes that are not your code (`node_modules/` never is); default `[]` |
| `debug` | Log what the package does; default `false` |

### 4. Use the API

```ts
import * as Upwatch from '@upwatch/react-native';

try {
  await checkout();
} catch (error) {
  Upwatch.captureException(error);                    // resolves to the event id
}

Upwatch.captureMessage('Checkout retried', 'warning');
Upwatch.setUser({ id: '42' });                        // null clears it
Upwatch.setTag('flavor', 'play');
Upwatch.setExtra('cart_items', 3);
Upwatch.setContext('cart', { items: 3 });
Upwatch.addBreadcrumb({ message: 'Applied coupon', category: 'checkout' });
Upwatch.setConsent(true);                             // with requireConsent
await Upwatch.flush(5000);
```

| JavaScript | |
|---|---|
| `captureException(error, { level })` | Handled error; resolves to the event id (`null` before `init()`) |
| `captureMessage(message, level)` | Message (default level `info`) |
| `setUser({ id, email, username, data } \| null)` | |
| `setTag` / `removeTag`, `setExtra` / `removeExtra`, `setContext`, `setScreen` | Scope of all following events, JavaScript and native |
| `addBreadcrumb({ message, category, type, level, data })` | Breadcrumb |
| `setConsent(granted)` | With `requireConsent` |
| `flush(timeoutMillis)`, `installId()`, `isEnabled()` | |
| `UpwatchErrorBoundary` | Props `fallback`, `onError(error, componentStack)` |
| `trackNavigation(navigationRef)` | Returns the function that stops tracking |

How errors count: a **fatal** JavaScript error ends the app in release builds; it is stored before
the app dies, sent on the next launch, and the session ends `crashed` (the native crash React Native
raises right after it is not reported twice). Other uncaught errors and promise rejections leave the
app running, so they count as errors (the session is `errored`). In development builds React Native
shows the red screen instead of ending the app, so a fatal error is an ordinary error there.

### Source maps

Release builds report positions in the minified bundle. The build uploads the bundle's source map
under its debug ID, and the backend turns positions back into files, lines and functions. Uploads
need `UPWATCH_AUTH_TOKEN` (scope `sourcemaps:write`). **Expo**: the config plugin adds both steps;
skip to [Over-the-air updates](#over-the-air-updates-expo).

**Android**: in `android/app/build.gradle`, after `apply plugin: "com.facebook.react"`:

```groovy
apply from: new File(["node", "--print", "require.resolve('@upwatch/react-native/package.json')"].execute(null, rootDir).text.trim(), "../scripts/upwatch.gradle")
```

Every release variant then runs `upwatchUploadSourceMap<Variant>` after React Native's bundle task.
The token can also be the Gradle property `upwatch.authToken` in `~/.gradle/gradle.properties`; the
DSN defaults to the one in the manifest (override with the `upwatch.dsn` property).

**iOS**: in the app target's "Bundle React Native code and images" build phase, add before the
`react-native-xcode.sh` line:

```sh
# Upwatch: keep the source map for the upload phase
export SOURCEMAP_FILE="$DERIVED_FILE_DIR/main.jsbundle.map"
```

Then add a **Run Script** phase after it, named "Upload Upwatch source map":

```sh
if [ -f "$PODS_ROOT/../.xcode.env" ]; then . "$PODS_ROOT/../.xcode.env"; fi
if [ -f "$PODS_ROOT/../.xcode.env.local" ]; then . "$PODS_ROOT/../.xcode.env.local"; fi
NODE_BINARY="${NODE_BINARY:-node}"
UPWATCH_DIR="$("$NODE_BINARY" --print "require('path').dirname(require.resolve('@upwatch/react-native/package.json'))")"
"$NODE_BINARY" "$UPWATCH_DIR/cli/index.js" xcode-build-phase
```

Uncheck "Show environment variables in build log" for this phase so the token is not printed. It
reads the DSN from the built `Info.plist`; Debug builds are skipped.

#### Over-the-air updates (Expo)

`eas update` and `expo export` produce new bundles with new debug IDs. Upload their maps after
exporting:

```bash
npx expo export --source-maps
UPWATCH_AUTH_TOKEN=uwt_… npx --no-install upwatch-react-native upload-expo-export --dir dist \
  --dsn "$UPWATCH_DSN"
```

Before version 0.3.0 this command had no `--dsn`: pass your DSN to both `--android-dsn` and `--ios-dsn`.

#### R8 mapping and native symbols (Android)

The step above uploads the source map only. Release builds with R8 (`minifyEnabled true`) or with native
code of their own also need the Upwatch Gradle plugin: without it, Kotlin, Java and C++ frames stay
unreadable, in native crashes and in errors of native modules. Add its repository to `pluginManagement` in
`android/settings.gradle`:

```groovy
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
        maven {
            url = "https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/maven"
            content { includeGroup("com.vasundharasolutions.upwatch") }
        }
    }
}
```

and the plugin at the very top of `android/app/build.gradle`, before the `apply plugin:` lines:

```groovy
plugins {
    id "com.vasundharasolutions.upwatch" version "0.3.0"
}

upwatch {
    dsn = "https://<key>@upwatch.vasundharasolutions.com/<project-id>"
}
```

Not in the `plugins {}` block of `settings.gradle`: there it fails with a class loader error, because it
cannot see the Android Gradle plugin. It takes the upload token from the same places as the source map
step; the token needs the scopes `mappings:write` and `native_symbols:write` too.

#### Upload settings

| Environment variable | |
|---|---|
| `UPWATCH_AUTH_TOKEN` | Upload token (required) |
| `UPWATCH_DSN` | DSN to upload to, instead of the one in the manifest / `Info.plist` |
| `UPWATCH_ANDROID_DSN`, `UPWATCH_IOS_DSN` | DSNs for `upload-expo-export`, instead of its options |
| `UPWATCH_RELEASE` | Release name, instead of the one computed from the build |
| `UPWATCH_SKIP=1` | Skip the upload |
| `UPWATCH_FAIL_ON_ERROR=1` | Fail the build when the upload fails (default: warning only) |

Any bundle can also be uploaded by hand:

```bash
npx --no-install upwatch-react-native upload-sourcemaps --bundle <bundle> --sourcemap <bundle.map> \
  --dsn <dsn> [--release <release>] [--dist <dist>] [--project-root <dir>] [--dry-run]
```

For crashes in native modules on iOS, also upload the app's dSYMs as described for
[iOS](#4-upload-dsyms).

---

## Check that it works

1. Build a **release** build (minified, so uploads run) with `UPWATCH_AUTH_TOKEN` set, and watch the
   build log for `upwatch:` lines confirming the upload.
2. Turn on the SDK's `debug` option and send a test event, for example
   `captureMessage("Upwatch test")` (any platform). It should show up in the panel within a minute.
3. Test a crash: crash the app on purpose, then **launch it again**. Crashes are stored on the device
   at crash time and sent on the next launch.
   - iOS: start the app from the home screen, not from Xcode's Run (the debugger blocks crash
     reporting).
   - React Native / Flutter: test in a release build; in debug builds a fatal JavaScript error only
     shows the red screen.
4. In the panel, check that the crash has a readable stack trace (function names, files, lines). If
   it only has addresses or minified names, the debug files of that build were not uploaded.

## Troubleshooting

| Symptom | What to check |
|---|---|
| No events at all | The DSN is in the right place for that OS (manifest meta-data / `Info.plist` / `options.dsn`); turn on `debug` and look for `upwatch` in Logcat / the Xcode console. With `requireConsent`, nothing is sent until `setConsent(true)` |
| Flutter / RN: "the native SDK is not running" | The DSN is missing for that OS: add it to both `AndroidManifest.xml` and `Info.plist` |
| Crashes missing on iOS | The app ran under the debugger. Relaunch from the home screen |
| Crash appears only after relaunch | Expected: crashes are sent on the next launch |
| Gradle cannot resolve `com.vasundharasolutions.upwatch` | Android apps: the repository is in both `pluginManagement` and `dependencyResolutionManagement`. Flutter / RN apps whose settings set `repositoriesMode` to `FAIL_ON_PROJECT_REPOS` or `PREFER_SETTINGS`: add the repository to `dependencyResolutionManagement` as in [Android step 1](#1-add-the-repository) |
| Stack traces show addresses or minified names | The debug files of that exact build were not uploaded: check the build log for `upwatch:` warnings (missing token, wrong scope, network) |
| `no upload token` warning | Set `UPWATCH_AUTH_TOKEN` (or the `upwatch.authToken` Gradle property) in the build environment |
| Upload refused over `http://` | Uploads go only over HTTPS (or to `localhost`) |
| Swift Package Manager resolves an old version | File › Packages › Update to Latest Package Versions; GitHub serves new raw files with a few minutes of caching |

---

## What is in this repository

Base URL: `https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main`

| Path | What |
|---|---|
| `maven/` | Android SDK (`com.vasundharasolutions.upwatch:upwatch-core`, `-android`, `-okhttp`, `-ndk`) and the Gradle plugin `com.vasundharasolutions.upwatch` |
| `ios/<version>/` | iOS SDK: `Upwatch.xcframework.zip` (dSYMs inside) and its `Upwatch.podspec` |
| `Package.swift`, `Upwatch.podspec` | iOS SDK, latest version (Swift Package Manager resolves versions from the `<version>` tags) |
| `flutter/upwatch_flutter/` | Flutter package, latest version (tags `upwatch_flutter-v<version>`) |
| `npm/` | React Native package tarballs, `upwatch-react-native-<version>.tgz` |

Released versions are never changed. To upgrade, change the version number in your build file (Android,
CocoaPods), the package rule (Swift Package Manager), the `ref` tag (Flutter) or the tarball URL
(React Native).

## Release (maintainers)

Each SDK repository has a script that writes its release into a checkout of this repository next to
it (`../upwatch-dist`). Released versions are never changed: bump the version first.

1. Native SDKs first (their versions can differ: Android releases on its own when iOS is unchanged):
   - `upwatch-android`: `scripts/publish-dist.sh`
   - `upwatch-ios`: `Scripts/publish-dist.sh`

   Commit here and push. After an iOS release, also `git tag <version>` and push the tag; never tag an
   Android-only version, because Swift Package Manager reads these tags as iOS releases.
2. Then the framework packages (Android version in their Gradle file, iOS version in
   `tool/fetch_native_sdks.sh`):
   - `upwatch-flutter`: `tool/publish_dist.sh`, then commit and `git tag upwatch_flutter-v<version>`
   - `upwatch-react-native`: `tool/publish_dist.sh`, then commit

   `git push origin main --tags`.

GitHub serves raw files with a few minutes of caching, so a new release can take a moment to appear.
