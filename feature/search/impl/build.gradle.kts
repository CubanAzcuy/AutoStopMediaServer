plugins {
    alias(libs.plugins.paparazzi)
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.composeCompiler)
    alias(libs.plugins.metro)
}

android {
    testOptions {
        unitTests.isReturnDefaultValues = true
    }
    namespace = "gives.robert.lgtv.feature.search.impl"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    // Navigation: feature destinations (api modules)
    implementation(project(":feature:search:api"))
    implementation(project(":feature:main:api"))
    implementation(project(":feature:accounts:api"))
    implementation(project(":feature:moviedetails:api"))
    implementation(project(":feature:player:api"))
    implementation(project(":data:library:api"))
    implementation(project(":core:ai:api"))
    implementation(project(":core:navigation"))
    implementation(project(":feature:settings:api"))

    // Shared: our own libraries
    implementation(project(":core:presenter"))
    implementation(project(":sdk:session"))
    implementation(project(":core:ui:components"))

    // Third party
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.runtime)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.tv.material)
    debugImplementation(libs.androidx.compose.ui.tooling)

    // Testing
    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.molecule.runtime)
    testImplementation(libs.turbine)
}
