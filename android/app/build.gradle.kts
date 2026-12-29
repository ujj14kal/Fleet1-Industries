import java.util.Base64
import java.util.Properties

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

// The upload key for the Play Store. Only on the computer that makes the store version.
val storeKey = Properties().apply {
    rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
}

android {
    namespace = "com.example.fleet1_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The store version brings its final name in login-store.json, next to the Firebase
        // values that belong to that name. Phones for testing keep the old one.
        applicationId = defines["ANDROID_APP_ID"]?.takeIf { it.isNotEmpty() } ?: "com.example.fleet1_app"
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

    signingConfigs {
        if (storeKey.isNotEmpty()) {
            create("store") {
                storeFile = file(storeKey.getProperty("storeFile"))
                storePassword = storeKey.getProperty("storePassword")
                keyAlias = storeKey.getProperty("keyAlias")
                keyPassword = storeKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Only a build with the final name is signed for the store. Test builds keep the
            // debug key, so that they install over the version already on the phone.
            val forStore = !defines["ANDROID_APP_ID"].isNullOrEmpty()
            // Google Play never lets an app change its ID, so a typing mistake must stop here.
            if (forStore && defines["ANDROID_APP_ID"] != "in.fleet1.logistics") {
                throw GradleException("ANDROID_APP_ID must be in.fleet1.logistics.")
            }
            if (forStore && storeKey.isEmpty()) {
                throw GradleException("android/key.properties is missing: the store version needs its upload key.")
            }
            // Without these the store version would show made-up data, or have no phone and Google login or map.
            if (forStore && defines["USE_SAMPLE_DATA"] != "false") {
                throw GradleException("The store version needs --dart-define=USE_SAMPLE_DATA=false.")
            }
            val missing = listOf("FIREBASE_APP_ID", "FIREBASE_API_KEY", "GOOGLE_WEB_CLIENT_ID", "GOOGLE_MAPS_ANDROID_KEY")
                .filter { defines[it].isNullOrEmpty() }
            if (forStore && missing.isNotEmpty()) {
                throw GradleException("The store version needs values for: ${missing.joinToString()}.")
            }
            signingConfig = signingConfigs.getByName(if (forStore) "store" else "debug")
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
