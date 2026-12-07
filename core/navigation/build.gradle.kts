plugins {
    alias(libs.plugins.androidLibrary)
}

android {
    namespace = "gives.robert.lgtv.navigation"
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
    // Third party
    api(libs.androidx.navigation3.runtime)
}
