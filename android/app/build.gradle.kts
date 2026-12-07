plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Apply Firebase native configuration only when the project owner adds the
// private/local google-services.json file. The repository intentionally omits it.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    namespace = "com.vtindex.crm"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.vtindex.crm"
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

    fun signingProp(name: String): String? =
        System.getenv(name) ?: findProperty(name) as String?

    signingConfigs {
        create("release") {
            val storeFilePath = signingProp("VTINDEX_RELEASE_STORE_FILE")
            if (storeFilePath != null) {
                storeFile = file(storeFilePath)
            }
            storePassword = signingProp("VTINDEX_RELEASE_STORE_PASSWORD")
            keyAlias = signingProp("VTINDEX_RELEASE_KEY_ALIAS")
            keyPassword = signingProp("VTINDEX_RELEASE_KEY_PASSWORD")
        }
    }

    buildTypes {
        release {
            val storeFilePath = signingProp("VTINDEX_RELEASE_STORE_FILE")
            val storePassword = signingProp("VTINDEX_RELEASE_STORE_PASSWORD")
            val keyAliasValue = signingProp("VTINDEX_RELEASE_KEY_ALIAS")
            val keyPassword = signingProp("VTINDEX_RELEASE_KEY_PASSWORD")
            if (storeFilePath != null && storePassword != null &&
                keyAliasValue != null && keyPassword != null) {
                signingConfig = signingConfigs.getByName("release")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

gradle.taskGraph.whenReady {
    val isReleaseBuild = allTasks.any { task ->
        val taskName = task.name.lowercase()
        taskName.contains("release")
    }
    if (isReleaseBuild) {
        val missingSigningConfig = listOf(
            "VTINDEX_RELEASE_STORE_FILE",
            "VTINDEX_RELEASE_STORE_PASSWORD",
            "VTINDEX_RELEASE_KEY_ALIAS",
            "VTINDEX_RELEASE_KEY_PASSWORD",
        ).filter { name ->
            (System.getenv(name)
                ?: findProperty(name) as String?) == null
        }
        if (missingSigningConfig.isNotEmpty()) {
            throw GradleException(
                "Release signing requires: ${missingSigningConfig.joinToString(", ")}"
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("androidx.biometric:biometric:1.1.0")
    implementation("com.google.android.play:core:1.10.3")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
