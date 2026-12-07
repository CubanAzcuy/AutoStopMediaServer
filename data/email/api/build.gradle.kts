plugins {
    alias(libs.plugins.androidLibrary)
}

// Emails from the TV (EndingReportEmails: "Report a bad ending" to the owner). The sending is data/email/impl.
android {
    namespace = "gives.robert.lgtv.data.email.api"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
