plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.metro)
}

// Wraps the server SDKs for the signed-in account: rating ceiling on the server, the exact age rule here, caching, per-account favourites and picks.
android {
    namespace = "gives.robert.lgtv.data.library.impl"
    compileSdk = 37

    defaultConfig {
        minSdk = 26
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    implementation(project(":core:coroutines"))
    api(project(":data:library:api"))
    implementation(project(":sdk:session"))
    implementation(project(":core:storage:api"))
    implementation(project(":integrations:commonsense:api"))
    implementation(project(":integrations:trakt:api"))
    implementation(libs.kotlinx.coroutines.core)

    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
