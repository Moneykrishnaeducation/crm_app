import java.util.Properties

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

val keystoreProperties = Properties().apply {
    val keystorePropertiesFile = rootProject.file("key.properties")
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}

fun resolveSigningProp(envName: String, keyPropName: String): String? {
    val raw = System.getenv(envName)
        ?: findProperty(envName) as String?
        ?: keystoreProperties.getProperty(envName)
        ?: keystoreProperties.getProperty(keyPropName)
    return raw?.trim()?.takeIf { it.isNotEmpty() }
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

    buildFeatures {
        buildConfig = true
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

        val appSigningSecret = (resolveSigningProp("VT_APP_SIGNING_SECRET", "vtAppSigningSecret")
            ?: "vti-flutter-app-gate-2026-hmac-v1").replace("\"", "\\\"")
        val releaseCertSha256 = (resolveSigningProp("VT_RELEASE_CERT_SHA256", "vtReleaseCertSha256")
            ?: "").replace("\"", "\\\"")
        buildConfigField("String", "VT_APP_SIGNING_SECRET", "\"$appSigningSecret\"")
        buildConfigField("String", "EXPECTED_SIGNING_CERT_SHA256", "\"$releaseCertSha256\"")
    }

    flavorDimensions += "distribution"
    productFlavors {
        create("play") {
            dimension = "distribution"
            buildConfigField("boolean", "ALLOW_IN_APP_APK_UPDATE", "false")
        }
        create("sideload") {
            dimension = "distribution"
            buildConfigField("boolean", "ALLOW_IN_APP_APK_UPDATE", "true")
        }
    }

    signingConfigs {
        create("release") {
            val storeFilePath = resolveSigningProp("VTINDEX_RELEASE_STORE_FILE", "storeFile")
            if (storeFilePath != null) {
                storeFile = file(storeFilePath)
            }
            storePassword = resolveSigningProp("VTINDEX_RELEASE_STORE_PASSWORD", "storePassword")
            keyAlias = resolveSigningProp("VTINDEX_RELEASE_KEY_ALIAS", "keyAlias")
            keyPassword = resolveSigningProp("VTINDEX_RELEASE_KEY_PASSWORD", "keyPassword")
        }
    }

    buildTypes {
        release {
            val storeFilePath = resolveSigningProp("VTINDEX_RELEASE_STORE_FILE", "storeFile")
            val storePassword = resolveSigningProp("VTINDEX_RELEASE_STORE_PASSWORD", "storePassword")
            val keyAliasValue = resolveSigningProp("VTINDEX_RELEASE_KEY_ALIAS", "keyAlias")
            val keyPassword = resolveSigningProp("VTINDEX_RELEASE_KEY_PASSWORD", "keyPassword")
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
        val requiredProps = listOf(
            "VTINDEX_RELEASE_STORE_FILE" to "storeFile",
            "VTINDEX_RELEASE_STORE_PASSWORD" to "storePassword",
            "VTINDEX_RELEASE_KEY_ALIAS" to "keyAlias",
            "VTINDEX_RELEASE_KEY_PASSWORD" to "keyPassword",
        )
        val missingSigningConfig = requiredProps
            .filter { (envName, keyPropName) -> resolveSigningProp(envName, keyPropName) == null }
            .map { (envName, _) -> envName }
        if (missingSigningConfig.isNotEmpty()) {
            throw GradleException(
                "Release signing requires: ${missingSigningConfig.joinToString(", ")}. " +
                    "Set them as environment variables, in ~/.gradle/gradle.properties, or in android/key.properties."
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
    implementation("com.google.android.play:feature-delivery:2.1.0")
    implementation("androidx.biometric:biometric:1.1.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
