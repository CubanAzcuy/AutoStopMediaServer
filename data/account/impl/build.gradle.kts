plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.metro)
}

// The account rules: PIN hashing (PinHasher), who may make sub accounts, signing in as the right session.
android {
    namespace = "gives.robert.lgtv.data.account.impl"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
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
    api(project(":data:account:api"))
    implementation(project(":core:storage:api"))
    implementation(project(":sdk:session"))
    implementation(libs.kotlinx.coroutines.core)

    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
