import java.util.Properties

plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.metro)
    alias(libs.plugins.kotlinxSerialization)
}

// The Gemini API key for spoken search, from local.properties (gemini.apiKey=…) or the
// GEMINI_API_KEY environment variable; never in the repo. Without one the app uses the model on the box.
val geminiApiKey: String = rootProject.file("local.properties")
    .takeIf { file -> file.exists() }
    ?.let { file -> Properties().apply { file.inputStream().use { input -> load(input) } }.getProperty("gemini.apiKey") }
    ?: System.getenv("GEMINI_API_KEY").orEmpty()

// The on-device language model (Gemma 3 1B through llama.cpp, a git submodule in src/main/cpp).
// After cloning: git submodule update --init core/ai/impl/src/main/cpp/llama.cpp
android {
    namespace = "gives.robert.lgtv.ai.impl"
    compileSdk = 37
    // The NDK installed here; llama.cpp builds with it for every ABI the app ships.
    ndkVersion = "25.2.9519653"

    defaultConfig {
        minSdk = 24
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        buildConfigField("String", "GEMINI_API_KEY", "\"$geminiApiKey\"")
        ndk {
            abiFilters += listOf("armeabi-v7a", "arm64-v8a", "x86_64")
        }
    }

    buildFeatures {
        buildConfig = true
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    // Unit tests run without Android: its Log calls do nothing there instead of failing.
    testOptions {
        unitTests.isReturnDefaultValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    implementation(project(":core:network"))
    api(project(":core:ai:api"))
    implementation(project(":sdk:api"))
    implementation(libs.kotlinx.coroutines.core)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.play.services.time)
    testImplementation(libs.junit)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.junit)
}
