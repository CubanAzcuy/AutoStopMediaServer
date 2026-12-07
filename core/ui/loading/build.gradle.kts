plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.metro)
}

android {
    namespace = "gives.robert.lgtv.ui.loading"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
