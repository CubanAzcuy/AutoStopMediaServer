plugins {
    alias(libs.plugins.androidLibrary)
}

android {
    namespace = "gives.robert.lgtv.sdk.jellyfin"
    compileSdk = 37

    defaultConfig {
        minSdk = 26
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    // Shared: our own libraries
    implementation(project(":core:network"))
    implementation(project(":sdk:api"))

    // Third party
    implementation(libs.jellyfin.core)

    testImplementation(libs.junit)
}
