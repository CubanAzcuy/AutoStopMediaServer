import java.util.Properties

plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.metro)
}

// Where "Report a bad ending" emails go, and the Gmail app password that sends them, from
// local.properties (reports.email=…, reports.gmailAppPassword=…); never in the repo. Without them,
// reports are only saved on the TV.
val localProperties = rootProject.file("local.properties")
    .takeIf { file -> file.exists() }
    ?.let { file -> Properties().apply { file.inputStream().use { input -> load(input) } } }
val reportsEmail: String = localProperties?.getProperty("reports.email").orEmpty()
val reportsPassword: String = localProperties?.getProperty("reports.gmailAppPassword").orEmpty()

// Emails from the TV: Gmail's SMTP server, signed in with the app password above.
android {
    namespace = "gives.robert.lgtv.data.email.impl"
    compileSdk = 37

    defaultConfig {
        minSdk = 26
        buildConfigField("String", "REPORTS_EMAIL", "\"$reportsEmail\"")
        buildConfigField("String", "REPORTS_GMAIL_APP_PASSWORD", "\"$reportsPassword\"")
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
    api(project(":data:email:api"))
    implementation(project(":core:storage:api"))
    implementation(libs.kotlinx.coroutines.core)

    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}
