plugins {
    alias(libs.plugins.androidLibrary)
}

// The signed-in account's content (LibraryRepository): the server's library with the account's age limit, favourites and picks. The rules are data/library/impl.
android {
    namespace = "gives.robert.lgtv.data.library.api"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    api(project(":sdk:api"))
    api(libs.kotlinx.coroutines.core)
}
