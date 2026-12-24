import java.util.Properties

plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.metro)
    alias(libs.plugins.kotlinxSerialization)
}

// The Trakt API app's client id (register one at trakt.tv/oauth/applications), from
// local.properties (trakt.clientId=…); never in the repo. New Trakt apps get no secret; an older
// one's goes in trakt.clientSecret. Without an id the app says Trakt isn't set up.
val localProperties: Properties = Properties().apply {
    rootProject.file("local.properties").takeIf { file -> file.exists() }?.inputStream()?.use { input -> load(input) }
}
val traktClientId: String = localProperties.getProperty("trakt.clientId").orEmpty()
val traktClientSecret: String = localProperties.getProperty("trakt.clientSecret").orEmpty()

android {
    namespace = "gives.robert.lgtv.trakt.impl"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
        buildConfigField("String", "TRAKT_CLIENT_ID", "\"$traktClientId\"")
        buildConfigField("String", "TRAKT_CLIENT_SECRET", "\"$traktClientSecret\"")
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
    implementation(project(":core:coroutines"))
    implementation(project(":core:network"))
    api(project(":integrations:trakt:api"))
    implementation(project(":core:storage:api"))
    implementation(libs.kotlinx.coroutines.core)

    // Third party
    implementation(libs.kotlinx.serialization.json)

    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
