plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.metro)
}

android {
    testOptions {
        unitTests.isReturnDefaultValues = true
    }
    namespace = "gives.robert.lgtv.sdk.session"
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
    api(project(":core:coroutines"))
    implementation(project(":core:network"))
    // Shared: our own libraries
    api(project(":sdk:api"))
    api(project(":core:presenter"))
    api(project(":core:storage:api"))
    implementation(project(":sdk:jellyfin"))
    implementation(project(":sdk:plex"))

    // Third party
    implementation(libs.kotlinx.coroutines.core)

    // Testing
    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
