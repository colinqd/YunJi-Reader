import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingKeys = linkedMapOf(
    "storeFile" to "YUNJI_SIGNING_STORE_FILE",
    "storePassword" to "YUNJI_SIGNING_STORE_PASSWORD",
    "keyAlias" to "YUNJI_SIGNING_KEY_ALIAS",
    "keyPassword" to "YUNJI_SIGNING_KEY_PASSWORD"
)
val signingEnv = signingKeys.mapValues { (_, env) -> providers.environmentVariable(env).orNull }
val useSigningEnv = signingEnv.values.any { it != null }
val signingProperties = rootProject.file("key.properties")
val localSigning = Properties()
val signingReadFailure = runCatching {
    if (!useSigningEnv && signingProperties.exists()) {
        signingProperties.inputStream().use { localSigning.load(it) }
    }
}.isFailure
val releaseSigning = signingKeys.mapValues { (key, _) ->
    (if (useSigningEnv) signingEnv[key] else localSigning.getProperty(key))?.takeIf { it.isNotBlank() }
}
val releaseStore = releaseSigning["storeFile"]?.let { rootProject.file(it) }

android {
    namespace = "com.example.yunji"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.example.yunji"
        // 兼容 API 24+ (Android 7.0 Nougat 及以上)
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = releaseStore
            storePassword = releaseSigning["storePassword"]
            keyAlias = releaseSigning["keyAlias"]
            keyPassword = releaseSigning["keyPassword"]
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            // ML Kit 仅添加中文语言包，对其他脚本类用 -dontwarn 抑制 R8 警告
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

val signingProblem = when {
    signingReadFailure -> "Cannot read android/key.properties."
    releaseSigning.values.any { it == null } ->
        "Configure all release signing fields in android/key.properties or all YUNJI_SIGNING_* variables."
    releaseStore?.isFile != true -> "The configured release keystore is not a file."
    else -> null
}
val verifyReleaseSigning = tasks.register("verifyReleaseSigning") {
    doLast {
        if (signingProblem != null) throw GradleException(signingProblem)
    }
}
tasks.matching { it.name in setOf("preReleaseBuild", "validateSigningRelease") }.configureEach {
    dependsOn(verifyReleaseSigning)
}

flutter {
    source = "../.."
}

dependencies {
    // ML Kit 中文文字识别（离线模型打包进 APK，无需 GMS）
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    testImplementation("junit:junit:4.13.2")
}
