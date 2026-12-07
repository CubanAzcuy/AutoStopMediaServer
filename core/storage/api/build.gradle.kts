plugins {
    alias(libs.plugins.androidLibrary)
}

// What the app stores and reads (ServerStore). The database behind it is core/storage/impl.
android {
    namespace = "gives.robert.lgtv.storage.api"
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
    api(project(":sdk:api")) // ServerKind
    api(project(":integrations:commonsense:api")) // CommonSenseReview
    api(libs.kotlinx.coroutines.core)
}
