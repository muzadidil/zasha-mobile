plugins {
    id("com.android.application")
    id("kotlin-android")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "online.zasha.zasha_mobile"
    compileSdk = flutter.compileSdkVersion
    // jni (transitive dari path_provider_android 2.3.1) REQUIRE NDK 28.
    // Pin eksplisit supaya Flutter SDK default (yang lebih lama) gak override.
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Core library desugaring — required oleh flutter_local_notifications
        // (pakai java.time di internal-nya, sementara minSdk app = 24).
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "online.zasha.zasha_mobile"
        // flutter.minSdkVersion = 24 (Flutter 3.41+), already >= 23 required by firebase_messaging
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Pair dgn isCoreLibraryDesugaringEnabled di compileOptions di atas.
    // Versi 2.0.4+ wajib untuk plugin flutter_local_notifications terbaru.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}
