import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing, read from `android/key.properties` — untracked, and listed
// in `android/.gitignore` beside `*.jks` so neither the passwords nor the key
// itself can be committed. `key.properties.example` documents the four keys.
//
// **An Android app is identified by the key that signed it, for its whole
// life.** Install a build signed with one key and the platform will refuse
// every later build signed with another: `INSTALL_FAILED_UPDATE_INCOMPATIBLE`,
// whose only remedy is uninstalling first. This app is a bad one to uninstall.
// `AndroidManifest.xml` sets `allowBackup="false"` — deliberately, because the
// store holds a child's practice history and the keychain-wrapped key that
// decrypts it — so uninstalling takes every event ever synced with it, and a
// re-sync recovers only what `recent_items` still lists.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.emrec.voortgang"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.emrec.voortgang"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        // Pinned, not flutter.targetSdkVersion: at 37 Android 17 blocks the
        // LAN connection the Nestwatch push makes unless ACCESS_LOCAL_NETWORK
        // is declared and granted, and a refusal looks like a timeout. Raise
        // it on purpose, with the permission. See android_target_sdk_test.
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Declared only when the file is there. An empty config would fail the
        // build with a null path, which reads as a broken build script rather
        // than as the missing file it is.
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                // Absolute, so it can live outside the repository — the whole
                // point of keeping it out of git is not having it here.
                storeFile = keystoreProperties.getProperty("storeFile")?.let { project.file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            } else {
                // **The debug key is a fallback, and it used to be the whole
                // policy.** `signingConfig = signingConfigs.getByName("debug")`
                // sat here under a TODO, which meant a release build produced
                // an artefact signed with a key Gradle generates on first use
                // and nothing preserves: it lives in `~/.android/debug.keystore`,
                // it is not in this repository, and on this machine that
                // directory does not currently exist at all. So the key would
                // be minted by whichever build ran first and lost with the
                // home directory — and the loss is only discovered later, at
                // the update that cannot be installed.
                //
                // Kept rather than removed so `flutter run --release` still
                // works on a machine with no keystore, which is a real and
                // ordinary thing to want. Loud, because the old version's
                // whole defect was being silent.
                signingConfig = signingConfigs.getByName("debug")
                project.logger.warn(
                    "\n" +
                        "WARNING: signing this release with the DEBUG key.\n" +
                        "  android/key.properties is missing, so this build is throwaway:\n" +
                        "  the debug key is generated per machine and preserved by nothing,\n" +
                        "  and an app installed with it can never be updated by a build\n" +
                        "  signed with any other key — only uninstalled, which destroys\n" +
                        "  the local store. See android/key.properties.example.\n"
                )
            }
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
