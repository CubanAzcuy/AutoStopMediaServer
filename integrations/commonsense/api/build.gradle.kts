plugins {
    alias(libs.plugins.androidLibrary)
}

// Common Sense Media ratings as the app sees them: the review, looking titles up, syncing a
// library, a title's rating. How (Apify, the database) is integrations/commonsense/impl.
android {
    namespace = "gives.robert.lgtv.commonsense.api"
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
    api(project(":sdk:api")) // officialRatingAge
    api(libs.kotlinx.coroutines.core)
}
