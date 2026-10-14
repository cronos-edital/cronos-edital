import java.io.File
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

fun signingValue(propertyName: String, environmentName: String): String? =
    keystoreProperties.getProperty(propertyName)?.takeIf { it.isNotBlank() }
        ?: System.getenv(environmentName)?.takeIf { it.isNotBlank() }

val releaseKeyAlias = signingValue("keyAlias", "ANDROID_KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "ANDROID_KEY_PASSWORD")
val releaseStoreFile = signingValue("storeFile", "ANDROID_KEYSTORE_PATH")
val releaseStorePassword = signingValue("storePassword", "ANDROID_KEYSTORE_PASSWORD")
val releaseStorePath = releaseStoreFile?.let { configuredPath ->
    val path = File(configuredPath)
    if (path.isAbsolute) path else project.file(configuredPath)
}

val releaseSigningValues = mapOf(
    "keyAlias" to releaseKeyAlias,
    "keyPassword" to releaseKeyPassword,
    "storeFile" to releaseStoreFile,
    "storePassword" to releaseStorePassword,
)
val missingReleaseSigningValues = releaseSigningValues
    .filterValues { it.isNullOrBlank() }
    .keys

val releaseSigningConfigured = missingReleaseSigningValues.isEmpty() &&
    releaseStorePath?.exists() == true

gradle.taskGraph.whenReady {
    val releaseTaskPresent = allTasks.any { task ->
        task.name.contains("Release", ignoreCase = true)
    }

    if (releaseTaskPresent) {
        check(missingReleaseSigningValues.isEmpty()) {
            "Assinatura de release nao configurada. Campos ausentes: " +
                missingReleaseSigningValues.joinToString(", ") +
                ". Configure android/key.properties ou as variaveis de ambiente ANDROID_KEY_ALIAS, " +
                "ANDROID_KEY_PASSWORD, ANDROID_KEYSTORE_PATH e ANDROID_KEYSTORE_PASSWORD."
        }

        check(releaseStorePath?.exists() == true) {
            "Keystore de release nao encontrado em: $releaseStoreFile"
        }
    }
}

android {
    namespace = "com.cronoseditais.admin"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.cronoseditais.admin"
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
        if (releaseSigningConfigured) {
            create("release") {
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
                storeFile = releaseStorePath
                storePassword = releaseStorePassword
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            if (releaseSigningConfigured) {
                signingConfig = signingConfigs.getByName("release")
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
