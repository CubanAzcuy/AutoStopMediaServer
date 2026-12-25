plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.metro)
}

// The app's HTTP: the one shared OkHttp client and the Ktor clients on top (HttpClients).
// Everything that talks to the network goes through here.
android {
    namespace = "gives.robert.lgtv.network"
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
    // In HttpClients' public API: Ktor's HttpClient, OkHttp's client (to derive from) and Json.
    api(libs.ktor.client.core)
    api(libs.ktor.client.okhttp)
    api(libs.kotlinx.serialization.json)
    implementation(libs.ktor.client.content.negotiation)
    implementation(libs.ktor.serialization.kotlinx.json)

    testImplementation(libs.junit)
}
