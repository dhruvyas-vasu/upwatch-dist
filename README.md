# Upwatch SDK releases

Binary releases of the Upwatch SDKs, until they are published to Maven Central, CocoaPods / Swift
Package Manager registries, pub.dev and npm. The SDK source is not here. Nothing needs a login.

Base URL: `https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main`

| Path | What |
|---|---|
| `maven/` | Android SDK (`com.vasundharasolutions.upwatch:upwatch-core`, `-android`, `-okhttp`, `-ndk`) and the Gradle plugin `com.vasundharasolutions.upwatch` |
| `ios/<version>/` | iOS SDK: `Upwatch.xcframework.zip` (dSYMs inside) and its `Upwatch.podspec` |
| `Package.swift`, `Upwatch.podspec` | iOS SDK, latest version (Swift Package Manager resolves versions from the `<version>` tags) |
| `flutter/upwatch_flutter/` | Flutter package, latest version (tags `upwatch_flutter-v<version>`) |
| `npm/` | React Native package tarballs, `upwatch-react-native-<version>.tgz` |

## Use

Android (`settings.gradle.kts`):

```kotlin
pluginManagement {
    repositories {
        gradlePluginPortal()
        google()
        mavenCentral()
        // Only Upwatch artifacts come from this repository, and Upwatch artifacts only from it.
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

```kotlin
// app/build.gradle.kts
plugins { id("com.vasundharasolutions.upwatch") version "0.2.1" }
dependencies { implementation("com.vasundharasolutions.upwatch:upwatch-android:0.4.1") }
```

iOS, Swift Package Manager: `https://github.com/dhruvyas-vasu/upwatch-dist.git`, from `0.4.1`,
product `Upwatch`. CocoaPods:

```ruby
pod 'Upwatch', :podspec => 'https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/ios/0.4.1/Upwatch.podspec'
```

Flutter (`pubspec.yaml`):

```yaml
dependencies:
  upwatch_flutter:
    git:
      url: https://github.com/dhruvyas-vasu/upwatch-dist.git
      path: flutter/upwatch_flutter
      ref: upwatch_flutter-v0.1.1
```

React Native:

```sh
npm install https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/npm/upwatch-react-native-0.1.1.tgz
```

The Flutter and React Native packages bundle the iOS SDK and get the Android SDK from `maven/` here.

## Release

Each SDK repository has a script that writes its release into a checkout of this repository next to
it (`../upwatch-dist`). Released versions are never changed: bump the version first.

1. Native SDKs first, under one version:
   - `upwatch-android`: `scripts/publish-dist.sh`
   - `upwatch-ios`: `Scripts/publish-dist.sh`

   Commit here, `git tag <version>`, `git push origin main <version>`.
2. Then the framework packages (they bundle or point at that native version):
   - `upwatch-flutter`: `tool/publish_dist.sh`, then commit and `git tag upwatch_flutter-v<version>`
   - `upwatch-react-native`: `tool/publish_dist.sh`, then commit

   `git push origin main --tags`.

GitHub serves raw files with a few minutes of caching, so a new release can take a moment to appear.
