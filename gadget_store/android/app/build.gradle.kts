import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val cachedEngine = providers.environmentVariable("GADGET_STORE_ARM64_ENGINE_LIBS").orNull
if (cachedEngine != null) {
    configurations.configureEach {
        exclude(group = "io.flutter", module = "arm64_v8a_debug")
    }
}

android {
    namespace = "com.example.labo567"
    compileSdk = flutter.compileSdkVersion
    val externalNdk = providers.environmentVariable("GADGET_STORE_NDK_PATH").orNull
    if (externalNdk == null) {
        ndkVersion = flutter.ndkVersion
    } else {
        ndkPath = externalNdk
        ndkVersion = Properties().apply {
            file("$externalNdk/source.properties").inputStream().use { load(it) }
        }.getProperty("Pkg.Revision")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    if (cachedEngine != null) {
        sourceSets.getByName("debug").jniLibs.srcDir(cachedEngine)
    }

    defaultConfig {
        if (cachedEngine != null) {
            ndk {
                abiFilters.clear()
                abiFilters.add("arm64-v8a")
            }
        }
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.labo567"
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
