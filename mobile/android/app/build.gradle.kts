plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.duckcoder.egeon_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.duckcoder.egeondeck.mobile"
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

    // O `dev` convive com o de verdade no mesmo aparelho. O link do código de
    // pareamento (`egeon://`) abre só o `prod`.
    flavorDimensions += "canal"
    productFlavors {
        create("prod") {
            dimension = "canal"
            manifestPlaceholders["egeonName"] = "Egeon"
            manifestPlaceholders["egeonScheme"] = "egeon"
        }
        create("dev") {
            dimension = "canal"
            applicationIdSuffix = ".dev"
            manifestPlaceholders["egeonName"] = "Egeon Dev"
            manifestPlaceholders["egeonScheme"] = "egeon-dev"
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

dependencies {
    // O proxy da página web da prévia, que a WebView do sistema não expõe.
    implementation("androidx.webkit:webkit:1.15.0")
}
