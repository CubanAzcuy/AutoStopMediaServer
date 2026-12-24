plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.composeCompiler)
    alias(libs.plugins.metro)
}

android {
    testOptions {
        unitTests.isReturnDefaultValues = true
    }
    namespace = "gives.robert.lgtv.feature.player.impl"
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
    implementation(project(":core:network"))
    // Navigation: feature destinations (api modules)
    implementation(project(":feature:player:api"))
    implementation(project(":feature:moviedetails:api"))
    implementation(project(":data:email:api"))
    implementation(project(":feature:main:api"))

    // Shared: our own libraries
    implementation(project(":core:presenter"))
    implementation(project(":sdk:session"))
    implementation(project(":data:library:api"))
    implementation(project(":core:ui:components"))
    implementation(project(":sdk:api"))

    // Third party
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.runtime)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.tv.material)
    implementation(libs.androidx.activity.compose)
    // The player engine (not wired up yet: PlayerPresenter is still the stub).
    implementation(libs.androidx.media3.exoplayer)
    implementation(libs.androidx.media3.exoplayer.hls)
    implementation(libs.androidx.media3.ui.compose)
    implementation(libs.androidx.media3.session)
    implementation(libs.androidx.media3.datasource.okhttp)
    // The other two players: VLC for files the hardware can't decode, mpv for anime.
    implementation(libs.libvlc)
    implementation(libs.libmpv)
    debugImplementation(libs.androidx.compose.ui.tooling)

    // Testing
    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.molecule.runtime)
    testImplementation(libs.turbine)
}
