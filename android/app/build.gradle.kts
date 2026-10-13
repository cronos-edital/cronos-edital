import java.io.File
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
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

fun projectOrEnvironmentValue(propertyName: String): String? =
    providers.gradleProperty(propertyName).orNull?.takeIf { it.isNotBlank() }
        ?: System.getenv(propertyName)?.takeIf { it.isNotBlank() }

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

val debugAdMobAppId = "ca-app-pub-3940256099942544~3347511713"
val releaseAdMobAppId = projectOrEnvironmentValue("ADMOB_APP_ID")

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

        check(!releaseAdMobAppId.isNullOrBlank()) {
            "ADMOB_APP_ID nao configurado para build release. " +
                "Use o App ID Android obtido no AdMob e configure a propriedade Gradle " +
                "-PADMOB_APP_ID ou a variavel de ambiente ADMOB_APP_ID."
        }
    }
}

android {
    namespace = "com.cronosedital.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.cronosedital.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["ADMOB_APP_ID"] = debugAdMobAppId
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
        getByName("debug") {
            applicationIdSuffix = ".umpvalidation"
            manifestPlaceholders["ADMOB_APP_ID"] = debugAdMobAppId
        }

        release {
            isMinifyEnabled = true
            isShrinkResources = true
            manifestPlaceholders["ADMOB_APP_ID"] = releaseAdMobAppId ?: debugAdMobAppId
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}
