import java.util.Properties
plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}
val keysFile = rootProject.file("key.properties")
val keys = Properties()
if (keysFile.exists()) keysFile.inputStream().use { keys.load(it) }
android {
    namespace = "com.rhris.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = JavaVersion.VERSION_17.toString() }
    defaultConfig {
        applicationId = "com.rhris.app"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    signingConfigs {
        if (keysFile.exists()) create("release") {
            storeFile = rootProject.file(keys.getProperty("storeFile"))
            storePassword = keys.getProperty("storePassword")
            keyAlias = keys.getProperty("keyAlias")
            keyPassword = keys.getProperty("keyPassword")
        }
        // Also sign the fallback APK for installers that read the JAR signature.
        configureEach {
            enableV1Signing = true
            enableV2Signing = true
            enableV3Signing = true
        }
    }
    packaging {
        // A single, smaller APK for direct download. Android extracts the device ABI.
        jniLibs.useLegacyPackaging = true
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (keysFile.exists()) "release" else "debug")
            isMinifyEnabled = true
            isShrinkResources = true
        }
    }
}
flutter { source = "../.." }
