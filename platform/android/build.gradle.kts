plugins {
    id("com.android.application") version "9.4.1" apply false
    id("com.android.library") version "9.4.1" apply false
}
// Swift Package Manager replaces its checkouts, so what is built from them stays here.
subprojects { if (name != "app") layout.buildDirectory = rootProject.layout.buildDirectory.dir(name) }
