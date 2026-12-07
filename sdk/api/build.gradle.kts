plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.kotlinxSerialization)
}

android {
    namespace = "gives.robert.lgtv.sdk.api"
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
    api(libs.kotlinx.coroutines.core)
    api(libs.ktor.client.core)
    implementation(libs.kotlinx.serialization.json)

    // Testing
    testImplementation(libs.junit)
}
