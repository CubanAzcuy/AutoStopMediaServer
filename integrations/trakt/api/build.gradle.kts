plugins {
    alias(libs.plugins.androidLibrary)
}

// Trakt as the app sees it (TraktApi and its models). The HTTP client is integrations/trakt/impl.
android {
    namespace = "gives.robert.lgtv.trakt.api"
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
    // AccountKey: whose Trakt it is.
    api(project(":core:storage:api"))
    api(libs.kotlinx.coroutines.core)
}
