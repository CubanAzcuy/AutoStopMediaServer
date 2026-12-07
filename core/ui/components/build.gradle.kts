plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.composeCompiler)
}

android {
    namespace = "gives.robert.lgtv.ui"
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
    // Shared: our own libraries
    api(project(":core:ui:glass"))
    api(project(":core:ui:loading"))
    implementation(project(":sdk:api"))

    // Third party
    implementation(platform(libs.androidx.compose.bom))
    api(libs.androidx.compose.ui.text.google.fonts)
    api(libs.glide)
    api(libs.glide.compose)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.tv.material)
    api(libs.haze) // HazeState is in our public signatures (glass components, LoadingBoard, TabTray)
    implementation(libs.haze.glass)
    implementation(libs.haze.glass.material3)
    implementation(libs.zxing.core)
    debugImplementation(libs.androidx.compose.ui.tooling)
    testImplementation(libs.junit)
}
