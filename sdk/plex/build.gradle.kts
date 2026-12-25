plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.kotlinxSerialization)
}

android {
    namespace = "gives.robert.lgtv.sdk.plex"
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
    implementation(project(":core:network"))
    // Shared: our own libraries
    implementation(project(":sdk:api"))

    // Third party
    implementation(libs.kotlinx.serialization.json)

    testImplementation(libs.junit)
}
