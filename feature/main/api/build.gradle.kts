plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.composeCompiler)
    alias(libs.plugins.kotlinxSerialization)
}

android {
    namespace = "gives.robert.lgtv.feature.main.api"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    // Shared API: SharedEvents exposes UiEvent and MediaItem, so tabs get them through this module
    api(project(":core:presenter"))
    api(project(":sdk:api"))
    api(project(":data:library:api"))
    api(project(":integrations:trakt:api"))

    api(project(":core:ui:components"))
    implementation(project(":feature:accounts:api"))

    // Third party
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.runtime)
    implementation(libs.androidx.navigation3.runtime)
    implementation(libs.kotlinx.serialization.json)
}
