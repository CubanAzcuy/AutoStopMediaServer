import java.util.Properties

plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.metro)
    alias(libs.plugins.kotlinxSerialization)
}

// The Apify token for the Common Sense lookups, from local.properties (apify.token=…) or the
// APIFY_TOKEN environment variable; never in the repo. Without one, a sync says so and stops.
val apifyToken: String = rootProject.file("local.properties")
    .takeIf { file -> file.exists() }
    ?.let { file -> Properties().apply { file.inputStream().use { input -> load(input) } }.getProperty("apify.token") }
    ?: System.getenv("APIFY_TOKEN").orEmpty()

// Common Sense Media ratings: looked up through an Apify actor, saved in the app's database,
// linked to the user's titles. What others see is integrations/commonsense/api.
android {
    namespace = "gives.robert.lgtv.commonsense.impl"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
        buildConfigField("String", "APIFY_TOKEN", "\"$apifyToken\"")
    }

    buildFeatures {
        buildConfig = true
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
    api(project(":integrations:commonsense:api"))
    implementation(project(":core:network"))
    implementation(project(":core:ai:api"))
    implementation(project(":core:storage:api"))
    implementation(project(":sdk:api"))
    implementation(project(":sdk:session"))
    implementation(project(":data:library:api"))
    implementation(libs.kotlinx.coroutines.core)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.androidx.work.runtime.ktx)

    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
