pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "HourGlass"
include(":app")
// The Kotlin that comes with the Swift packages this app uses. `swift-multiplatform android build` writes the list.
val modules = file("../../.build/android-modules.txt")
require(modules.exists()) { "Run this once in the app's folder: swift-multiplatform android build" }
modules.readLines().filter { it.isNotBlank() }.forEach {
    val (name, folder) = it.split("\t")
    include(":$name"); project(":$name").projectDir = file(folder)
}
