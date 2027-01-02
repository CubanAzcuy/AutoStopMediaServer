// swift-tools-version: 6.0
import PackageDescription

// Screens found from general to specific: render -> form -> platform, each falling back to the one
// before. The tool keeps a package's list of replaced files current and writes each screen's
// chooser; the plugin runs it for a module.
let package = Package(
    name: "screen-fallback",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "screen-fallback", targets: ["screen-fallback"]),
        .plugin(name: "ScreenFallbackPlugin", targets: ["ScreenFallbackPlugin"]),
    ],
    targets: [
        .target(name: "ScreenFallback"),
        .executableTarget(name: "screen-fallback", dependencies: ["ScreenFallback"]),
        .plugin(
            name: "ScreenFallbackPlugin",
            capability: .buildTool(),
            dependencies: ["screen-fallback"],
        ),
        .testTarget(name: "ScreenFallbackTests", dependencies: ["ScreenFallback"]),
    ],
)
