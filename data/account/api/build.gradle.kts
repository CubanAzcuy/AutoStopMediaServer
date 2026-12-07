plugins {
    alias(libs.plugins.androidLibrary)
}

// Accounts as the app uses them: the saved accounts, signing in with a PIN, and the owner's sub accounts. The rules are data/account/impl.
android {
    namespace = "gives.robert.lgtv.data.account.api"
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
    api(project(":core:storage:api")) // SavedServer, SavedUser
    api(project(":sdk:session")) // SubAccountMode
    api(libs.kotlinx.coroutines.core)
}
