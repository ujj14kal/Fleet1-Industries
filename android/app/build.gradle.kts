import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Values of `--dart-define-from-file`, so that they are in no committed file. Flutter
// hands every define to Gradle in base64.
val defines = (project.findProperty("dart-defines") as String? ?: "")
    .split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .associate { it.substringBefore("=") to it.substringAfter("=") }

// Android starts Firebase with these by itself when a notification arrives and the app
// is closed. Without login.json there are none, and no notifications.
val firebaseValues = mapOf(
    "google_app_id" to "FIREBASE_APP_ID",
    "google_api_key" to "FIREBASE_API_KEY",
    "gcm_defaultSenderId" to "FIREBASE_SENDER_ID",
    "project_id" to "FIREBASE_PROJECT_ID",
)

android {
    namespace = "com.example.fleet1_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.fleet1_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["googleMapsKey"] = defines["GOOGLE_MAPS_ANDROID_KEY"] ?: ""
        for ((name, define) in firebaseValues) {
            defines[define]?.takeIf { it.isNotEmpty() }?.let { resValue("string", name, it) }
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
