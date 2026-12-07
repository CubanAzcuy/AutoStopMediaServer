plugins {
    alias(libs.plugins.androidLibrary)
    alias(libs.plugins.sqldelight)
    alias(libs.plugins.metro)
}

android {
    namespace = "gives.robert.lgtv.storage.impl"
    compileSdk = 37

    defaultConfig {
        minSdk = 24
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

/*
 * The app's database. Tables and queries live in the .sq files in src/main/sqldelight/gives/robert/lgtv/storage/db;
 * SQLDelight generates the Kotlin (LookingGlassDatabase, *Queries) at build time.
 *
 * Changing a table before release (now): edit the CREATE TABLE in the .sq file, then add the next
 * <version>.sqm next to the .sq files (1.sqm upgrades version 1 to 2, and so on) that wipes: drop
 * every table and create them in the new shape, like 1.sqm. Installed copies start empty.
 *
 * After release, keep users' data instead:
 *  1. Snapshot the current schema first: ./gradlew :core:storage:generateDebugLookingGlassDatabaseSchema
 *     (writes src/main/sqldelight/databases/<version>.db; commit it).
 *  2. Edit the CREATE TABLE in the .sq file to the new shape.
 *  3. Add <version>.sqm with the ALTER TABLE statements that get there.
 *  4. Turn verifyMigrations back on; ./gradlew :core:storage:verifySqlDelightMigration then checks
 *     the migrations produce the .sq schema (it needs the .db snapshots, so it's off while wiping).
 *     (Run it on its own, not in the same Gradle call as step 1: Gradle rejects the pair.)
 */
sqldelight {
    databases {
        create("LookingGlassDatabase") {
            packageName.set("gives.robert.lgtv.storage.db")
            schemaOutputDirectory.set(file("src/main/sqldelight/databases"))
            // Off while migrations just wipe (no .db snapshots to check against). See above.
            verifyMigrations.set(false)
        }
    }
}

dependencies {
    // Shared: our own libraries
    api(project(":core:storage:api"))

    // Third party
    api(libs.kotlinx.coroutines.core)
    implementation(libs.sqldelight.android.driver)
    implementation(libs.sqldelight.coroutines)

    // Testing
    testImplementation(project(":core:testing"))
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.sqldelight.sqlite.driver)
    testImplementation(libs.turbine)
}
