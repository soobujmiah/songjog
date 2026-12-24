plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.songjog.songjog"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.songjog.songjog"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // A fixed signing key keeps the app's SHA-1 the same on every build, which
    // Google sign-in needs. CI restores it from repository secrets into
    // SONGJOG_KEYSTORE_PATH; the key itself is never committed. Without it
    // (local builds, forks) the per-machine debug key is used as before.
    val songjogKeystore = System.getenv("SONGJOG_KEYSTORE_PATH")?.takeIf { it.isNotBlank() && file(it).exists() }
    if (songjogKeystore != null) {
        signingConfigs {
            create("songjog") {
                storeFile = file(songjogKeystore)
                storePassword = System.getenv("SONGJOG_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("SONGJOG_KEY_ALIAS")
                keyPassword = System.getenv("SONGJOG_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        debug {
            if (songjogKeystore != null) signingConfig = signingConfigs.getByName("songjog")
        }
        release {
            // Not a production release signing setup: release-variant builds are
            // structural checks only and are not distributed.
            signingConfig = signingConfigs.getByName(if (songjogKeystore != null) "songjog" else "debug")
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

dependencies {
    // FlutterFragmentActivity for the app lock needs an AppCompat theme.
    implementation("androidx.appcompat:appcompat:1.7.0")
}
