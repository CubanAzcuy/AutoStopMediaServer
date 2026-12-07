plugins {
    alias(libs.plugins.androidLibrary)
}

// What the app asks questions with (LanguageModel). How they're answered is core/ai/impl.
android {
    namespace = "gives.robert.lgtv.ai.api"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    api(libs.kotlinx.coroutines.core)
}
