import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keys = Properties()
val keyFile = rootProject.file("key.properties")
if (keyFile.isFile) keyFile.inputStream().use { keys.load(it) }
val releaseKeys = mapOf(
    "storeFile" to "MMR_STORE_FILE", "storePassword" to "MMR_STORE_PASSWORD",
    "keyAlias" to "MMR_KEY_ALIAS", "keyPassword" to "MMR_KEY_PASSWORD"
).mapValues { (key, env) -> System.getenv(env) ?: keys.getProperty(key) }

android {
    namespace = "com.minimeeting.mnr_flutter"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    androidResources { noCompress += "task" }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.minimeeting.mnr_flutter"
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

    signingConfigs {
        if (releaseKeys.values.all { !it.isNullOrBlank() }) {
            create("distribution") {
                storeFile = rootProject.file(requireNotNull(releaseKeys["storeFile"]))
                storePassword = releaseKeys["storePassword"]
                keyAlias = releaseKeys["keyAlias"]
                keyPassword = releaseKeys["keyPassword"]
            }
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("distribution")
            proguardFiles("proguard-rules.pro")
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
    // Native recording taps the same WebRTC tracks as flutter_webrtc 1.8.0.
    implementation("io.github.webrtc-sdk:android:150.7871.10")
    implementation("com.google.mediapipe:tasks-vision:0.10.35")
    implementation("com.google.mlkit:text-recognition:16.0.1")
    implementation("com.google.mlkit:barcode-scanning:17.3.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
