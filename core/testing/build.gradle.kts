plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.composeCompiler)
}

// UserApi and an ActiveSdk over them, instead of a copy in every feature's tests.
android {
    namespace = "gives.robert.lgtv.testing"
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
    api(project(":core:coroutines"))
    api(project(":core:presenter"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.runtime)
    api(libs.kotlinx.coroutines.test)
    api(libs.molecule.runtime)
    api(project(":sdk:api"))
    api(project(":sdk:session"))
    api(project(":core:storage:api"))
    api(project(":core:ai:api"))
    api(project(":data:library:api"))
    api(project(":data:account:api"))
    api(project(":integrations:trakt:api"))
}
