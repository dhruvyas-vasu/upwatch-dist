group = "com.vasundharasolutions.upwatch.flutter"
version = "0.1.0"

buildscript {
    val kotlinVersion = "2.4.20"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:9.3.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

// The Upwatch Android SDK is a binary dependency (closed source), released to the Maven repository
// in upwatch-dist. Gradle properties of the app (android/gradle.properties) change where it comes from:
//   upwatch.maven.url=<url>     another Maven repository
//   upwatch.maven.local=true    mavenLocal, for unreleased SDK changes (tool/build_native_sdks.sh)
val upwatchMavenUrl: String = providers.gradleProperty("upwatch.maven.url").orNull
    ?: "https://raw.githubusercontent.com/dhruvyas-vasu/upwatch-dist/main/maven"
val upwatchMavenLocal: Boolean = providers.gradleProperty("upwatch.maven.local").orNull == "true"

// The app module resolves this plugin's dependencies too, so the repository goes to every project
// of the build, not only this one.
rootProject.allprojects {
    repositories {
        google()
        mavenCentral()
        if (upwatchMavenLocal) {
            mavenLocal {
                content { includeGroup("com.vasundharasolutions.upwatch") }
            }
        } else {
            maven {
                setUrl(upwatchMavenUrl)
                content { includeGroup("com.vasundharasolutions.upwatch") }
            }
        }
    }
}

plugins {
    id("com.android.library")
}

android {
    namespace = "com.vasundharasolutions.upwatch.flutter"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
        }
    }

    defaultConfig {
        minSdk = 24
        consumerProguardFiles("consumer-rules.pro")
    }

    testOptions {
        unitTests {
            isReturnDefaultValues = true
            all {
                it.useJUnitPlatform()
                it.outputs.upToDateWhen { false }
                it.testLogging {
                    events("passed", "skipped", "failed")
                }
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Keep in step with the native SDK version this package is tested with.
    implementation("com.vasundharasolutions.upwatch:upwatch-android:0.4.0")
    implementation("com.vasundharasolutions.upwatch:upwatch-ndk:0.4.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    testImplementation("org.jetbrains.kotlin:kotlin-test")
}
