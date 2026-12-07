plugins {
    alias(libs.plugins.paparazzi)
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.composeCompiler)
    alias(libs.plugins.metro)
}

android {
    namespace = "gives.robert.lgtv.feature.accounts.impl"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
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
    implementation(project(":feature:main:api"))
    implementation(project(":feature:serveradd:api"))
    implementation(project(":feature:accounts:api"))

    // Shared: our own libraries
    implementation(project(":core:ui:loading"))
    implementation(project(":sdk:api"))
    implementation(project(":core:presenter"))
    implementation(project(":core:navigation"))
    implementation(project(":sdk:session"))
    implementation(project(":core:storage:api"))
    implementation(project(":data:account:api"))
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
    testImplementation(project(":data:account:impl")) // the real repository, over the shared fake stores
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.molecule.runtime)
    testImplementation(libs.turbine)
}
