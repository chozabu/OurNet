import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Play upload key. key.properties is gitignored; without it release builds
// fall back to debug signing so `flutter run --release` still works locally.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "org.chozabu.ournet"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "29.0.14206865"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent once published to Google Play.
        applicationId = "org.chozabu.ournet"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        manifestPlaceholders["appLabel"] = "ournet"
    }

    // Builds: `--flavor full` (sideload, development) has everything;
    // `--flavor play` is the Google Play build, without the friend network's
    // VpnService (src/full), which Play refuses for OurNet; `--flavor fdroid`
    // is the F-Droid build: the VPN but none of Google's libraries, so no
    // Firebase push wake-up (src/gms). Its Dart side needs
    // app/fdroid/prepare.sh first. All keep the same application ID.
    flavorDimensions += "store"
    productFlavors {
        create("full") { dimension = "store" }
        create("play") { dimension = "store" }
        create("fdroid") { dimension = "store" }
    }
    sourceSets {
        getByName("full") {
            java.srcDir("src/gms/kotlin")
            res.srcDir("src/gms/res")
        }
        getByName("play") {
            java.srcDir("src/gms/kotlin")
            res.srcDir("src/gms/res")
        }
        getByName("fdroid") {
            java.srcDir("src/full/kotlin")
        }
    }

    signingConfigs {
        if (keystoreProperties.containsKey("storeFile")) {
            create("upload") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        // Profile builds are for measurement. A separate application ID keeps
        // `flutter drive --profile` from replacing the installed app or its data.
        getByName("profile") {
            applicationIdSuffix = ".profile"
            manifestPlaceholders["appLabel"] = "OurNet profile"
        }
        release {
            signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
        }
    }
    testBuildType = "profile"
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
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("junit:junit:4.13.2")
    // Flutter integration_test also packages the runner in profile builds;
    // keep host and instrumentation versions consistent under AGP 9.
    add("profileImplementation", "androidx.test:runner:1.7.0")
    add("profileImplementation", "junit:junit:4.13.2")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Push wake-up (src/gms PushWake.kt). Configured by res/values/firebase.xml
    // rather than the google-services plugin, so builds without it work. Not
    // in the F-Droid build.
    add("fullImplementation", "com.google.firebase:firebase-messaging:25.0.0")
    add("playImplementation", "com.google.firebase:firebase-messaging:25.0.0")
    implementation("androidx.work:work-runtime:2.11.2")
    // Conversation shortcuts for Direct Share (ShareShortcuts.kt).
    implementation("androidx.core:core:1.17.0")
    // NoiseSuppressor.kt implements flutter_webrtc's capture hook, whose
    // interface comes from the WebRTC SDK; keep this equal to the version in
    // flutter_webrtc's android/build.gradle.
    compileOnly("io.github.webrtc-sdk:android:150.7871.01")
}
