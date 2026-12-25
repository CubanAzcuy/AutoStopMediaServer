import java.util.Properties

plugins {
    alias(libs.plugins.paparazzi)
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.composeCompiler)
    alias(libs.plugins.metro)
}

// What the address field starts with, from local.properties (server.address=…); never in the repo.
// Without it the field starts empty.
val localProperties: Properties = Properties().apply {
    rootProject.file("local.properties").takeIf { file -> file.exists() }?.inputStream()?.use { input -> load(input) }
}
val serverAddress: String = localProperties.getProperty("server.address").orEmpty()

android {
    namespace = "gives.robert.lgtv.feature.serveradd.impl"
    compileSdk = 37

    defaultConfig {
        minSdk = 26
        buildConfigField("String", "SERVER_ADDRESS", "\"$serverAddress\"")
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    // Navigation: feature destinations (api modules)
    implementation(project(":feature:main:api"))
    implementation(project(":feature:serveradd:api"))
    implementation(project(":feature:serverselect:api"))
    implementation(project(":feature:settings:api"))

    // Shared: our own libraries
    implementation(project(":core:ui:loading"))
    implementation(project(":sdk:api"))
    implementation(project(":core:presenter"))
    implementation(project(":sdk:session"))
    implementation(project(":core:storage:api"))
    implementation(project(":core:ui:components"))

    // Third party
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.runtime)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.tv.material)
    implementation(libs.haze)
    debugImplementation(libs.androidx.compose.ui.tooling)

    // Testing
    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.molecule.runtime)
    testImplementation(libs.turbine)
    testImplementation(project(":core:navigation"))
}
