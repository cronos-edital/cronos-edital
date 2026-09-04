import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.trackereditais.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.trackereditais.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val keyPropertiesFile = listOf(
        project.file("../key.properties"),
        rootProject.file("key.properties"),
        rootProject.file("android/key.properties"),
    ).firstOrNull { it.isFile }
        ?: throw GradleException(
            "android/key.properties não encontrado. Procurado em: " +
                "${project.file("../key.properties")}, ${rootProject.file("key.properties")}, " +
                rootProject.file("android/key.properties"),
        )
    val keyProperties = Properties()
    keyPropertiesFile.inputStream().use { keyProperties.load(it) }

    signingConfigs {
        create("release") {
            val storeFilePath = keyProperties["storeFile"]?.toString()
                ?: throw GradleException("storeFile is missing from android/key.properties")
            val configuredStoreFile = File(storeFilePath)
            storeFile = if (configuredStoreFile.isAbsolute) {
                configuredStoreFile
            } else {
                File(keyPropertiesFile.parentFile, storeFilePath)
            }
            storePassword = keyProperties["storePassword"]?.toString()
                ?: throw GradleException("storePassword is missing from android/key.properties")
            keyAlias = keyProperties["keyAlias"]?.toString()
                ?: throw GradleException("keyAlias is missing from android/key.properties")
            keyPassword = keyProperties["keyPassword"]?.toString()
                ?: throw GradleException("keyPassword is missing from android/key.properties")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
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
