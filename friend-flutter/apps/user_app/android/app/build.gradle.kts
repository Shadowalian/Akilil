import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Phone notifications: android/app/google-services.json from the Firebase
// console. Without it the app builds and runs, but gets no push.
if (file("google-services.json").exists()) apply(plugin = "com.google.gms.google-services")

// The release key: android/key.properties (never committed), with storeFile,
// storePassword, keyAlias and keyPassword.
val keyFile = rootProject.file("key.properties")
val releaseKey = Properties().apply { if (keyFile.exists()) keyFile.inputStream().use { load(it) } }

android {
    namespace = "app.akilil.user"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Needed by the reminder notifications on older Android.
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // Permanent once the app is in a store.
        applicationId = "app.akilil.user"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyFile.exists()) create("release") {
            storeFile = rootProject.file(releaseKey.getProperty("storeFile"))
            storePassword = releaseKey.getProperty("storePassword")
            keyAlias = releaseKey.getProperty("keyAlias")
            keyPassword = releaseKey.getProperty("keyPassword")
        }
    }

    buildTypes {
        all { manifestPlaceholders["cleartext"] = "true" }
        release {
            // Plain http only for a test build: -Pcleartext=true
            manifestPlaceholders["cleartext"] = (project.findProperty("cleartext") ?: "false").toString()
            // Without key.properties the build gets the debug key: fine for
            // trying it on a phone, refused by Google Play.
            signingConfig = signingConfigs.getByName(if (keyFile.exists()) "release" else "debug")
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
