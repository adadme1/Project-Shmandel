import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.google.devtools.ksp")
}

android {
    namespace = "com.shmandel.app"
    compileSdk = 34

    val localProps = Properties().apply {
        val f = rootProject.file("local.properties")
        if (f.exists()) f.inputStream().use { load(it) }
    }
    fun prop(name: String): String? =
        (project.findProperty(name) as String?) ?: localProps.getProperty(name) ?: System.getenv(name)

    defaultConfig {
        applicationId = "com.shmandel.app"
        minSdk = 26
        targetSdk = 34
        versionCode = 6
        versionName = "0.3.2"

        val baseUrl = (project.findProperty("SHMANDEL_BASE_URL") as String?) ?: "https://app.yassuo.uk/"
        val authToken = (project.findProperty("SHMANDEL_AUTH_TOKEN") as String?)
            ?: (project.findProperty("USER_1_TOKEN") as String?)
            ?: System.getenv("USER_1_TOKEN")
            ?: "dev-token-u1"
        buildConfigField("String", "BASE_URL", "\"$baseUrl\"")
        buildConfigField("String", "API_BASE_URL", "\"$baseUrl\"")
        buildConfigField("String", "AUTH_TOKEN", "\"$authToken\"")
    }

    signingConfigs {
        val ksPath = prop("SHMANDEL_KEYSTORE_FILE")
        val ksPass = prop("SHMANDEL_KEYSTORE_PASSWORD")
        val ksAlias = prop("SHMANDEL_KEY_ALIAS")
        val keyPass = prop("SHMANDEL_KEY_PASSWORD")
        if (!ksPath.isNullOrBlank() && !ksPass.isNullOrBlank() && !ksAlias.isNullOrBlank() && !keyPass.isNullOrBlank()) {
            val ksFile = rootProject.file(ksPath)
            if (ksFile.exists()) {
                create("release") {
                    storeFile = ksFile
                    storePassword = ksPass
                    keyAlias = ksAlias
                    keyPassword = keyPass
                }
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("androidx.activity:activity-compose:1.9.3")

    implementation(platform("androidx.compose:compose-bom:2024.10.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")

    // Room
    implementation("androidx.room:room-runtime:2.6.1")
    implementation("androidx.room:room-ktx:2.6.1")
    ksp("androidx.room:room-compiler:2.6.1")

    // Retrofit + OkHttp
    implementation("com.squareup.retrofit2:retrofit:2.11.0")
    implementation("com.squareup.retrofit2:converter-gson:2.11.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")

    // Coil
    implementation("io.coil-kt:coil-compose:2.7.0")

    // Glance Widget
    implementation("androidx.glance:glance-appwidget:1.1.1")
    implementation("androidx.glance:glance-material3:1.1.1")

    // FCM
    implementation("com.google.firebase:firebase-messaging-ktx:24.1.0")

    // Location (one-shot FusedLocationProviderClient only; no GeofencingClient)
    implementation("com.google.android.gms:play-services-location:21.3.0")

    // MapLibre (Slice 3 CodexMapScreen)
    implementation("org.maplibre.gl:android-sdk:11.5.1")

    // Coroutines
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")

    // WorkManager (keep 2.9.1 for compileSdk 34)
    implementation("androidx.work:work-runtime-ktx:2.9.1")
}

if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}
