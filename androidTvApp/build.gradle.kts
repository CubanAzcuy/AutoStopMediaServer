plugins {
    alias(libs.plugins.androidApplication)
    alias(libs.plugins.composeCompiler)
    alias(libs.plugins.kotlinxSerialization)
    alias(libs.plugins.metro)
    alias(libs.plugins.aboutLibraries)
}

android {
    // VLC and mpv each bundle the NDK's C++ runtime; the app can only ship one copy per ABI.
    // Both are built against the shared libc++, which is backwards compatible; keep the first found.
    packaging {
        jniLibs {
            pickFirsts += "**/libc++_shared.so"
        }
    }
    namespace = "gives.robert.lgtv.tv"
    compileSdk = 37

    defaultConfig {
        applicationId = "gives.robert.lgtv.tv"
        minSdk = 26
        targetSdk = 37
        versionCode = 1
        versionName = "1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    // One APK per CPU type, each with only its own native libs (the players' are ~60 MB per type).
    // TV boxes are ARM: most run 32-bit apps (armeabi-v7a), the SHIELD and a few newer ones 64-bit
    // (arm64-v8a). x86_64 is for the emulator only. installDebug picks each device's own APK.
    splits {
        abi {
            isEnable = true
            reset()
            include("armeabi-v7a", "arm64-v8a", "x86_64")
            isUniversalApk = false
        }
    }

    buildTypes {
        // As fast as it can be: R8 shrinks, optimizes and inlines the code (Compose especially gains),
        // unused resources go, and it isn't debuggable. Keep rules for what R8 can't see: proguard-rules.pro.
        getByName("release") {
            isMinifyEnabled = true
            isShrinkResources = true
            isDebuggable = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
        // Release-like build for measuring performance on the TV: R8 on, not debuggable, signed with the debug key.
        // Debug builds of Compose run far slower (no R8, debuggable ART), so jank numbers from them mislead.
        create("benchmark") {
            initWith(getByName("release"))
            isMinifyEnabled = true
            isDebuggable = false
            signingConfig = signingConfigs.getByName("debug")
            matchingFallbacks += listOf("release")
        }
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
    implementation(project(":integrations:commonsense:impl"))
    // Navigation: feature destinations (api modules)
    implementation(project(":feature:gallery:api"))
    implementation(project(":feature:home:api"))
    implementation(project(":feature:main:api"))
    implementation(project(":feature:movies:api"))
    implementation(project(":feature:moviedetails:api"))
    implementation(project(":feature:player:api"))
    implementation(project(":feature:search:api"))
    implementation(project(":feature:serveradd:api"))
    implementation(project(":feature:accounts:api"))
    implementation(project(":feature:commonsense:api"))
    implementation(project(":feature:serverselect:api"))
    implementation(project(":feature:settings:api"))
    implementation(project(":feature:shows:api"))
    implementation(project(":feature:start:api"))

    // Features: screens registered in AppNavigation
    implementation(project(":feature:gallery:impl"))
    implementation(project(":feature:home:impl"))
    implementation(project(":feature:main:impl"))
    implementation(project(":feature:movies:impl"))
    implementation(project(":feature:moviedetails:impl"))
    implementation(project(":feature:player:impl"))
    implementation(project(":feature:search:impl"))
    implementation(project(":feature:serveradd:impl"))
    implementation(project(":feature:accounts:impl"))
    implementation(project(":feature:commonsense:impl"))
    implementation(project(":feature:serverselect:impl"))
    implementation(project(":feature:settings:impl"))
    implementation(project(":feature:shows:impl"))
    implementation(project(":feature:start:impl"))

    // Shared: our own libraries
    implementation(project(":core:ui:loading"))
    implementation(project(":core:ai:impl"))
    implementation(project(":core:coroutines"))
    implementation(project(":core:navigation"))
    implementation(project(":sdk:api"))
    implementation(libs.glide)
    implementation(libs.glide.okhttp)
    implementation(project(":core:presenter"))
    implementation(project(":sdk:session"))
    implementation(project(":core:storage:api"))
    implementation(project(":core:storage:impl"))
    implementation(project(":data:account:impl"))
    implementation(project(":data:library:impl"))
    implementation(project(":data:email:impl"))
    implementation(project(":integrations:trakt:impl"))
    implementation(project(":core:ui:components"))

    // Third party
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.viewmodel.navigation3)
    implementation(libs.androidx.navigation3.runtime)
    implementation(libs.androidx.navigation3.ui)
    implementation(libs.androidx.tv.material)
    implementation(libs.androidx.work.runtime.ktx)
    implementation(libs.kotlinx.serialization.json)
    debugImplementation(libs.androidx.compose.ui.test.manifest)

    // Testing
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(libs.androidx.test.runner)
}

// Generates R.raw.aboutlibraries (every dependency and its license) for the Attributions screen.
aboutLibraries {
    collect {
        // Overrides for licenses the plugin can't identify on its own (the Jellyfin SDK's LGPL-3.0).
        configPath = file("config/aboutlibraries")
    }
}
