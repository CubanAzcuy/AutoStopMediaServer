// swift-tools-version:6.0
// swiftlint:disable file_length - a manifest is one file
import Foundation
import PackageDescription

// Hour Glass in Swift, for phones, TVs, Mac, Linux and the browser, with Swift Multiplatform.
// source/ is the app: every module is a folder. platform/ has each platform's own project and
// start. The web app is built with COMPOSE_PLATFORM=web. The Kotlin app (androidTvApp, core, data,
// feature, integrations, sdk) stays beside it until this one can replace it.
//
// A screen is found from general to specific, render -> form -> platform, each falling back to the
// one before:
//   render     what draws the screens: native (Swift Multiplatform's UI library; a module's folder
//              `ui`), terminal (text, as the command `hourglass`; a module's folder `terminal`), or
//              none (the logic tests).
//   form       phone, tv or desktop. One build serves several (an Android build is a phone and a
//              TV), so the form is chosen while the app runs, by the one function that picks a
//              screen's layout; a form's folder is never left out here.
//   platform   where it runs: android, apple (iPhone, iPad, Apple TV and Mac), linux, web (the
//              native screens in a browser), windows.
// Render and platform are chosen when building, by leaving the other folders out: that is this
// file's job. COMPOSE_PLATFORM says both in one word, as it always has: android, apple, linux or
// web is that platform drawn natively; terminal is the terminal render on the platform of the
// computer that builds; none is no screens and no platform. COMPOSE_TESTS, on any platform, is the
// logic tests. COMPOSE_RENDER sets the render alone.
enum Render: String { case native, terminal, none }

let platformNames = ["android", "apple", "linux", "web", "windows"]
let formNames = ["phone", "tv", "desktop"]
/// The folder of each render that has screens.
let renderFolders = ["ui", "terminal"]
let thisComputer: String = {
    #if os(Linux)
    "linux"
    #elseif os(Windows)
    "windows"
    #else
    "apple"
    #endif
}()
let asked = Context.environment["COMPOSE_PLATFORM"] ?? thisComputer
/// `swift-multiplatform test` builds the tests and the modules they need on this computer, without
/// the screens.
let isTestingLogic =
    Context.environment["COMPOSE_TESTS"] != nil || asked == "none"
    || Context.environment["COMPOSE_RENDER"] == "none"
let render: Render =
    isTestingLogic
    ? .none
    : Context.environment["COMPOSE_RENDER"].flatMap(Render.init)
        ?? (asked == "terminal" ? .terminal : .native)
/// Nil for `none`: no platform's folder is built.
let platform: String? =
    platformNames.contains(asked) ? asked : asked == "terminal" ? thisComputer : nil
let isWeb = platform == "web"
/// HG_STORES=web runs the tests on the web app's stores, kept in memory, in place of the
/// database's.
let testsWebStores = isTestingLogic && Context.environment["HG_STORES"] == "web"

// The libraries come from GitHub; Package.resolved keeps which version, `swift package update`
// brings the newest. To work on them too, put their repos side by side and set
// SWIFT_MULTIPLATFORM_LOCAL to that folder.
func library(_ repo: String) -> Package.Dependency {
    Context.environment["SWIFT_MULTIPLATFORM_LOCAL"].map { .package(path: "\($0)/\(repo)") }
        ?? .package(url: "https://github.com/CubanAzcuy/\(repo).git", branch: "main")
}
/// Writes each screen's chooser between its forms, and fails the build when `replacedFiles` is out
/// of date (tools/swift/screen-fallback). Not for the logic tests, which have no screens.
func screenFallbackPlugin() -> [Target.PluginUsage] {
    render == .none ? [] : [.plugin(name: "ScreenFallbackPlugin", package: "screen-fallback")]
}
/// What a module's code for this render depends on: the controls shared by its screens and the
/// library that draws them.
func renderDependencies() -> [Target.Dependency] {
    switch render {
        case .native: ["CoreUI", ui, glass]
        case .terminal: ["CoreTerminalUI", terminal]
        case .none: []
    }
}

// Inside a render, a more specific file replaces the general one: a platform's own version of a
// file (`ui/linux/Bar.swift` for `ui/Bar.swift`), and a form's version of a screen
// (`ui/tv/HomeTv.swift`, for which a chooser `Home` is written by the plugin, with the general
// `ui/Home.swift` as its fallback). SwiftPM keeps a manifest's result while its text stays the
// same, so looking for those files here would pass over a new one: the list is written here
// instead, by `tools/swift/screen-fallback/refresh`, and the plugin fails the build with that
// instruction when it is out of date. Paths are from this folder.
// swiftlint:disable:next line_length - the tool looks for the next line as it is written
// screen-fallback:begin  Written by `screen-fallback refresh`: the files a more specific file replaces, by platform.
let replacedFiles: [String: [String]] = [
    "android": [
        "source/feature/accounts/impl/ui/parental/ParentalPage.swift",
        "source/feature/commonsense/impl/ui/CommonSenseList.swift",
        "source/feature/details/impl/ui/DetailsBody.swift",
        "source/feature/details/impl/ui/OverviewContent.swift",
        "source/feature/details/impl/ui/TitleBack.swift",
        "source/feature/gallery/impl/ui/BoardDemoBody.swift",
        "source/feature/gallery/impl/ui/DemoFullScreen.swift",
        "source/feature/gallery/impl/ui/DemoPageBody.swift",
        "source/feature/gallery/impl/ui/GalleryList.swift",
        "source/feature/gallery/impl/ui/TopBarDemoBody.swift",
        "source/feature/gallery/impl/ui/TypographyBody.swift",
        "source/feature/library/impl/ui/LibraryGrid.swift",
        "source/feature/search/impl/ui/SearchBody.swift",
        "source/feature/settings/impl/ui/AttributionsPage.swift",
        "source/feature/settings/impl/ui/CreditPane.swift",
        "source/feature/settings/impl/ui/SettingsList.swift",
    ],
    "apple": [
        "source/feature/accounts/impl/ui/parental/ParentalPage.swift",
        "source/feature/commonsense/impl/ui/CommonSenseList.swift",
        "source/feature/details/impl/ui/DetailsBody.swift",
        "source/feature/details/impl/ui/OverviewContent.swift",
        "source/feature/details/impl/ui/TitleBack.swift",
        "source/feature/gallery/impl/ui/BoardDemoBody.swift",
        "source/feature/gallery/impl/ui/DemoFullScreen.swift",
        "source/feature/gallery/impl/ui/DemoPageBody.swift",
        "source/feature/gallery/impl/ui/GalleryList.swift",
        "source/feature/gallery/impl/ui/TopBarDemoBody.swift",
        "source/feature/gallery/impl/ui/TypographyBody.swift",
        "source/feature/library/impl/ui/LibraryGrid.swift",
        "source/feature/search/impl/ui/SearchBody.swift",
        "source/feature/settings/impl/ui/AttributionsPage.swift",
        "source/feature/settings/impl/ui/CreditPane.swift",
        "source/feature/settings/impl/ui/SettingsList.swift",
    ],
    "linux": [
        "source/feature/accounts/impl/ui/parental/ParentalPage.swift",
        "source/feature/commonsense/impl/ui/CommonSenseList.swift",
        "source/feature/details/impl/ui/DetailsBody.swift",
        "source/feature/details/impl/ui/OverviewContent.swift",
        "source/feature/details/impl/ui/TitleBack.swift",
        "source/feature/gallery/impl/ui/BoardDemoBody.swift",
        "source/feature/gallery/impl/ui/DemoFullScreen.swift",
        "source/feature/gallery/impl/ui/DemoPageBody.swift",
        "source/feature/gallery/impl/ui/GalleryList.swift",
        "source/feature/gallery/impl/ui/TopBarDemoBody.swift",
        "source/feature/gallery/impl/ui/TypographyBody.swift",
        "source/feature/library/impl/ui/LibraryGrid.swift",
        "source/feature/search/impl/ui/SearchBody.swift",
        "source/feature/settings/impl/ui/AttributionsPage.swift",
        "source/feature/settings/impl/ui/CreditPane.swift",
        "source/feature/settings/impl/ui/SettingsList.swift",
    ],
    "web": [
        "source/feature/accounts/impl/ui/parental/ParentalPage.swift",
        "source/feature/commonsense/impl/ui/CommonSenseList.swift",
        "source/feature/details/impl/ui/DetailsBody.swift",
        "source/feature/details/impl/ui/OverviewContent.swift",
        "source/feature/details/impl/ui/TitleBack.swift",
        "source/feature/gallery/impl/ui/BoardDemoBody.swift",
        "source/feature/gallery/impl/ui/DemoFullScreen.swift",
        "source/feature/gallery/impl/ui/DemoPageBody.swift",
        "source/feature/gallery/impl/ui/GalleryList.swift",
        "source/feature/gallery/impl/ui/TopBarDemoBody.swift",
        "source/feature/gallery/impl/ui/TypographyBody.swift",
        "source/feature/library/impl/ui/LibraryGrid.swift",
        "source/feature/search/impl/ui/SearchBody.swift",
        "source/feature/settings/impl/ui/AttributionsPage.swift",
        "source/feature/settings/impl/ui/CreditPane.swift",
        "source/feature/settings/impl/ui/SettingsList.swift",
    ],
    "windows": [
        "source/feature/accounts/impl/ui/parental/ParentalPage.swift",
        "source/feature/commonsense/impl/ui/CommonSenseList.swift",
        "source/feature/details/impl/ui/DetailsBody.swift",
        "source/feature/details/impl/ui/OverviewContent.swift",
        "source/feature/details/impl/ui/TitleBack.swift",
        "source/feature/gallery/impl/ui/BoardDemoBody.swift",
        "source/feature/gallery/impl/ui/DemoFullScreen.swift",
        "source/feature/gallery/impl/ui/DemoPageBody.swift",
        "source/feature/gallery/impl/ui/GalleryList.swift",
        "source/feature/gallery/impl/ui/TopBarDemoBody.swift",
        "source/feature/gallery/impl/ui/TypographyBody.swift",
        "source/feature/library/impl/ui/LibraryGrid.swift",
        "source/feature/search/impl/ui/SearchBody.swift",
        "source/feature/settings/impl/ui/AttributionsPage.swift",
        "source/feature/settings/impl/ui/CreditPane.swift",
        "source/feature/settings/impl/ui/SettingsList.swift",
    ],
]
// screen-fallback:end

/// The files of the module in `path` that a more specific file replaces on this build's platform,
/// as paths from the module.
func replaced(in path: String) -> [String] {
    (platform.flatMap { replacedFiles[$0] } ?? []).filter { $0.hasPrefix(path + "/") }
        .map { String($0.dropFirst(path.count + 1)) }
}

/// Where a folder for `platform` can be in a module: by itself, in a render's folder, or in a
/// form's folder in a render's.
func foldersOf(platform name: String) -> [String] {
    [name]
        + renderFolders.flatMap { render in
            ["\(render)/\(name)"] + formNames.map { "\(render)/\($0)/\(name)" }
        }
}

/// A module is a folder. Of the folders inside it, it keeps this build's render and platform and
/// leaves the others out:
///   ui, terminal                           the render's screens; the other render's folder is left
///                                          out ui/tv, ui/desktop ...                  a form's own
///                                          layouts, where they differ; always kept (the form is
///                                          chosen while running, by a chooser the plugin writes)
///   android, apple, linux, web, windows    what only that platform needs; the other platforms' are
///                                          left out, wherever they are: ui/linux, ui/tv/android,
///                                          terminal/windows ...
/// `nativeOnly`: files and folders that are really the native render's but are not in `ui` yet; the
/// terminal leaves them out. `sql`: the folder has .sq and .sqm files, which GRDBSq's plugin turns
/// into Swift.
func module(
    _ name: String,
    _ path: String,
    _ dependencies: [Target.Dependency] = [],
    sql: Bool = false,
    plugins: [Target.PluginUsage] = [],
    nativeOnly: [String] = [],
) -> Target {
    var leftOut = render == .native ? [] : ["ui"]
    leftOut += platformNames.filter { $0 != platform }.flatMap(foldersOf)
    leftOut += render == .terminal ? nativeOnly.filter { !leftOut.contains($0) } : ["terminal"]
    // A replaced file in a folder that is left out anyway is not named again.
    leftOut += replaced(in: path).filter { file in !leftOut.contains { file.hasPrefix($0 + "/") } }
    return .target(
        name: name,
        dependencies: dependencies,
        path: path,
        exclude: leftOut.filter {
            FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/\(path)/\($0)")
        },
        plugins: [.plugin(name: "SafeDIGenerator", package: "SafeDI")]
            + (sql ? [.plugin(name: "SQLCodegenPlugin", package: "grdb-sq")] : []) + plugins
            + screenFallbackPlugin(),
    )
}
/// A feature is two modules. `api` is the key that opens it, for other features; `impl` is its
/// presenter, state and events, and its screens: in the folder `ui` for the native render, in
/// `terminal` for the terminal. Only the app depends on an `impl`. `terminal`: what only its
/// terminal screens depend on.
func feature(
    _ name: String,
    _ path: String,
    api: [Target.Dependency] = [],
    impl: [Target.Dependency] = [],
    terminal: [Target.Dependency] = [],
    nativeOnly: [String] = [],
) -> [Target] {
    [
        module("Feature\(name)Api", "\(path)/api", [navigation] + api),
        module(
            "Feature\(name)Impl",
            "\(path)/impl",
            [
                .init(stringLiteral: "Feature\(name)Api"), "CorePresenter", "CoreNavigation",
                "SdkApi", runtime, di,
            ]
                + impl + renderDependencies() + (render == .terminal ? terminal : []),
            nativeOnly: nativeOnly,
        ),
    ]
}
/// The logic tests of one module. The terminal build leaves them out and has its own
/// (`terminalTargets`).
func tests(_ name: String, _ folder: String, _ dependencies: [Target.Dependency]) -> Target {
    .testTarget(name: name, dependencies: dependencies, path: "tests/\(folder)")
}

/// The shared screens `import SwiftMultiplatform`; in a browser that name stands for
/// `CoreMultiplatformWeb`, the web UI and its glass (see the end of this file).
let ui: Target.Dependency =
    isWeb
    ? "CoreMultiplatformWeb" : .product(name: "SwiftMultiplatform", package: "swift-multiplatform")
/// The glass and the blur, a product of its own; in a browser `CoreGlassWeb` stands for it (see the
/// end of this file).
let glass: Target.Dependency =
    isWeb
    ? "CoreGlassWeb"
    : .product(name: "SwiftMultiplatformGlass", package: "swift-multiplatform")
/// The controls of Apple's devices, and Material 3's of Android and Linux. Not for a browser,
/// whose UI library has both.
let designControls: [Target.Dependency] =
    isWeb
    ? []
    : [
        .product(
            name: "SwiftMultiplatformCupertino",
            package: "swift-multiplatform",
            condition: .when(platforms: [.iOS, .tvOS, .macOS, .macCatalyst]),
        ),
        .product(
            name: "SwiftMultiplatformMaterial3",
            package: "swift-multiplatform",
            condition: .when(platforms: [.android, .linux]),
        ),
    ]
let tvMaterial = Target.Dependency.product(
    name: "SwiftMultiplatformTvMaterial",
    package: "swift-multiplatform",
)
let runtime = Target.Dependency.product(
    name: "SwiftMultiplatformRuntime",
    package: "swift-multiplatform",
)
let headless = Target.Dependency.product(
    name: "SwiftMultiplatformMolecule",
    package: "swift-multiplatform",
)  // a presenter without a screen, for tests
let http = Target.Dependency.product(
    name: "SwiftMultiplatformHttp",
    package: "swift-multiplatform-http",
)
let udp = Target.Dependency.product(
    name: "SwiftMultiplatformUdp",
    package: "swift-multiplatform-udp",
)  // finding servers on the local network
let storage = Target.Dependency.product(
    name: "SwiftMultiplatformStorage",
    package: "swift-multiplatform-storage",
)
let database = Target.Dependency.product(name: "GRDBSq", package: "grdb-sq")
// it checks the tree of dependencies and writes the code that makes it
let di = Target.Dependency.product(name: "SafeDI", package: "SafeDI")
let navigation = Target.Dependency.product(
    name: "SwiftMultiplatformNavigation",
    package: "swift-multiplatform-navigation",
)
let navigationUI = Target.Dependency.product(
    name: "SwiftMultiplatformNavigationUI",
    package: "swift-multiplatform-navigation",
)
let images = Target.Dependency.product(name: "TileUI", package: "tile")
let imageLoading = Target.Dependency.product(name: "TileCore", package: "tile")
let video = Target.Dependency.product(
    name: "SwiftMultiplatformVideo",
    package: "swift-multiplatform-video",
)
// The page's half of the video library: a video element with hls.js.
let videoBrowser = Target.Dependency.product(
    name: "SwiftMultiplatformVideoBrowser",
    package: "swift-multiplatform-video",
)
// Linux's player, over libmpv, which is loaded while the app runs.
let videoMpv = Target.Dependency.product(
    name: "SwiftMultiplatformVideoMpv",
    package: "swift-multiplatform-video",
    condition: .when(platforms: [.linux]),
)
// What a browser has in their place.
let keyValue = Target.Dependency.product(
    name: "SwiftMultiplatformKeyValue",
    package: "swift-multiplatform-storage",
)
let web = Target.Dependency.product(
    name: "SwiftMultiplatformWebBrowser",
    package: "swift-multiplatform-web",
)
let keyValueIndexedDB = Target.Dependency.product(
    name: "SwiftMultiplatformKeyValueIndexedDB",
    package: "swift-multiplatform-storage",
)
let webNavigation = Target.Dependency.product(
    name: "SwiftMultiplatformWebNavigation",
    package: "swift-multiplatform-web",
)
let javaScript = Target.Dependency.product(name: "JavaScriptKit", package: "JavaScriptKit")
let javaScriptEvents = Target.Dependency.product(
    name: "JavaScriptEventLoop",
    package: "JavaScriptKit",
)
/// Foundation as the shared code uses it (`Data`, the JSON coders, dates, locks). A web app can't
/// have all of Foundation, whose ICU data is tens of MB: the folder web has FoundationEssentials
/// and the browser's own `Intl`.
let basics = Target.target(
    name: "CoreBasics",
    dependencies: isWeb ? [javaScript, keyValue] : [],
    path: "source/core/basics",
    exclude: [isWeb ? "foundation" : "web"],
)
/// The stores without a database: in a web page the browser keeps them.
let webStoresDependencies: [Target.Dependency] = [
    "CoreStorageApi", "SdkApi", "CoreBasics", keyValue, di,
]
/// The database's stores, or the web's: the same module name, so that the app above them is the
/// same.
let storageImpl: Target =
    isWeb
    ? module("CoreStorageImpl", "source/core/storage/web", webStoresDependencies)
    : testsWebStores
        ? .target(
            name: "CoreStorageImpl",
            dependencies: webStoresDependencies,
            path: "source/core/storage",
            exclude: ["api", "impl"],
            sources: ["web", "web-test-names"],
            plugins: [.plugin(name: "SafeDIGenerator", package: "SafeDI")],
        )
        : module(
            "CoreStorageImpl",
            "source/core/storage/impl",
            ["CoreStorageApi", "SdkApi", "CoreBasics", database, storage, runtime, di],
            sql: true,
        )

let terminal = Target.Dependency.product(
    name: "SwiftMultiplatformTerminal",
    package: "swift-multiplatform-terminal",
)

/// What the app is wired from, whatever draws it.
let appModules: [Target.Dependency] = [
    "CoreUILogic", "SdkApi", "SdkPlex", "SdkJellyfin", "SdkSession",
    "CoreStorageApi", "CoreStorageImpl", "DataAccountApi", "DataAccountImpl", "DataLibraryApi",
    "DataLibraryImpl",
    "FeatureStartApi", "FeatureStartImpl", "FeatureAccountsApi", "FeatureAccountsImpl",
    "FeatureServerAddApi", "FeatureServerAddImpl", "FeatureHomeApi", "FeatureHomeImpl",
    "FeatureLibraryApi", "FeatureLibraryImpl", "FeatureMainApi", "FeatureMainImpl",
    "FeatureDetailsApi", "FeatureDetailsImpl",
    "FeatureSearchApi", "FeatureSearchImpl", "CoreAiApi", "CoreAiImpl",
    "FeaturePlayerApi", "FeaturePlayerImpl",
    "DataEmailApi", "DataEmailImpl", "FeatureMusicApi", "FeatureMusicImpl",
    "IntegrationsTraktApi", "IntegrationsTraktImpl", "IntegrationsCommonSenseApi",
    "IntegrationsCommonSenseImpl",
    "FeatureSettingsApi", "FeatureSettingsImpl", "FeatureCommonSenseApi", "FeatureCommonSenseImpl",
    "FeatureGalleryApi", "FeatureGalleryImpl",
]
/// The app module `SharedApp` (source/app): the wiring, the back stack, and each navigation key's
/// route. By render:
///   native     App.swift and the platform's folder, over CoreUI, the UI library, pictures and
///              video
///   terminal   the folder `terminal`, over CoreTerminalUI and the terminal library, with the
///              computer behind CoreHost's protocols and mpv as the player
let appDependencies: [Target.Dependency] = {
    switch render {
        case .terminal:
            ["CoreNavigation", "CorePresenter", "CoreTerminalUI", "CoreBasics"] + appModules
                + [
                    "CoreHostApi", "CoreHostImpl", "CoreOutsidePlayerApi", "CoreOutsidePlayerImpl",
                    "CoreOutsidePlayerMpv",
                    terminal, runtime, http, storage, di, navigation,
                ]
        case .native, .none:
            ["CoreNavigation", "CorePresenter", "CoreUI", "CoreBasics"] + appModules
                + [ui, runtime, http, di, navigation]
                + (isWeb
                    ? [
                        keyValue, keyValueIndexedDB, javaScript, web, "CorePictures",
                        "CorePicturesWeb", webNavigation,
                    ]
                    : [tvMaterial, storage, navigationUI, images, imageLoading])
                // For what the device plays (`DeviceMedia`).
                + (render == .native ? (isWeb ? [video, videoBrowser] : [video]) : [])
    }
}()

/// What the terminal render adds to the modules every render has. Its shared controls are
/// `CoreTerminalUI`, the counterpart of `CoreUI`. What differs between a Mac, Linux and Windows is
/// behind protocols (`CoreHostApi`, `CoreOutsidePlayerApi`), with a folder for each platform in the
/// `impl` beside them. mpv, driven as a program, is the video engine.
let terminalTargets: [Target] =
    render != .terminal
    ? []
    : [
        module(
            "CoreTerminalUI",
            "source/core/terminalui",
            ["CoreUILogic", "SdkApi", terminal, runtime],
        ),
        module("CoreHostApi", "source/core/host/api"),
        module("CoreHostImpl", "source/core/host/impl", ["CoreHostApi", di]),
        module("CoreOutsidePlayerApi", "source/core/outsideplayer/api"),
        module(
            "CoreOutsidePlayerImpl",
            "source/core/outsideplayer/impl",
            ["CoreOutsidePlayerApi", di],
        ),
        module(
            "CoreOutsidePlayerMpv",
            "source/core/outsideplayer/mpv",
            ["CoreOutsidePlayerApi", "CoreHostApi", "FeaturePlayerApi", runtime],
        ),
        .executableTarget(
            name: "hourglass",
            dependencies: ["SharedApp"],
            path: "platform/terminal",
            exclude: ["README.md", "WINDOWS.md", "build.sh", "windows"],
        ),
        tests(
            "CoreOutsidePlayerMpvTests",
            "outsideplayer-mpv",
            ["CoreOutsidePlayerMpv", "CoreOutsidePlayerApi", "FeaturePlayerApi"],
        ),
        // The screens driven as text, with the app's presenters over servers that are not real.
        tests("TerminalTests", "terminal", appDependencies + ["SharedApp"]),
    ]

let package = Package(
    name: "HourGlass",
    // 17.4 and 14.4 are the video library's
    platforms: [.iOS("17.4"), .tvOS("17.4"), .macOS("14.4")],
    // for the Xcode project in platform/ios
    products: [.library(name: "SharedApp", targets: ["SharedApp"])],
    dependencies: [
        library("swift-multiplatform"), library("swift-multiplatform-navigation"),
        library("swift-multiplatform-http"), library("swift-multiplatform-udp"),
        library("swift-multiplatform-storage"),
        .package(url: "https://github.com/dfed/SafeDI.git", from: "2.4.6"),
    ]
        // No database or picture loader in a browser; the video library has a web half of its own.
        + (isWeb
            ? [
                library("swift-multiplatform-web"), library("swift-multiplatform-video"),
                .package(
                    url: "https://github.com/swiftwasm/JavaScriptKit.git",
                    .upToNextMinor(from: "0.65.0"),
                ),
            ]
            : [library("grdb-sq")]
                // Pictures and drawn video are the native render's: the terminal does not ask for
                // libraries that need the UI library, which is not there on every platform a
                // terminal is (Windows).
                + (render == .terminal
                    ? [] : [library("tile"), library("swift-multiplatform-video")]))
        + (render == .terminal ? [library("swift-multiplatform-terminal")] : [])
        + (render == .none ? [] : [.package(path: "tools/swift/screen-fallback")]),
    targets: [
        basics,
        module("CoreNavigation", "source/core/navigation", [navigation]),
        module(
            "CorePresenter",
            "source/core/presenter",
            ["CoreNavigation", "CoreBasics", navigation, runtime, di],
        ),
        module("CoreUILogic", "source/core/uilogic", ["SdkApi", "CoreBasics"]),
        .target(name: "CorePictures", path: "source/core/pictures/api"),
        // In a browser there is no TV material, and no picture loader: `CorePictures` has the
        // browser fetch them.
    ]
        + (render == .terminal
            ? []
            : [
                module(
                    "CoreUI",
                    "source/core/ui",
                    ["CoreBasics", "CoreUILogic", "CorePresenter", "SdkApi", ui, glass, runtime]
                        + designControls
                        + (isWeb
                            ? [
                                "CorePictures", "CorePicturesWeb", "CoreDeviceWeb", "CoreFontsWeb",
                                "CoreTileWeb", "CoreTileUIWeb",
                            ] : [tvMaterial, images]),
                )
            ]) + [
            module("SdkApi", "source/sdk/api"),
            module("SdkPlex", "source/sdk/plex", ["SdkApi", "CoreBasics", http, di]),
            module("SdkJellyfin", "source/sdk/jellyfin", ["SdkApi", "CoreBasics", http, udp, di]),
            module("CoreStorageApi", "source/core/storage/api", ["SdkApi"]),
            storageImpl,
            module(
                "SdkSession",
                "source/sdk/session",
                ["SdkApi", "SdkPlex", "SdkJellyfin", "CoreStorageApi", http, di],
            ),
            module("DataAccountApi", "source/data/account/api", ["SdkApi", "CoreStorageApi"]),
            module(
                "DataAccountImpl",
                "source/data/account/impl",
                ["DataAccountApi", "CoreStorageApi", "SdkApi", "SdkSession", "CoreBasics", di],
            ),
            module(
                "DataLibraryApi",
                "source/data/library/api",
                ["SdkApi", "CoreStorageApi", "SdkSession"],
            ),
            module(
                "DataLibraryImpl",
                "source/data/library/impl",
                ["DataLibraryApi", "CoreStorageApi", "SdkApi", "SdkSession", "CoreBasics", di],
            ),
            module("CoreAiApi", "source/core/ai/api"),
            // A web build gets no key from the computer that builds it: no plugin writes one in
            // (see the folder web).
            module(
                "CoreAiImpl",
                "source/core/ai/impl",
                ["CoreAiApi", "SdkApi", "CoreBasics", http, di],
                plugins: isWeb ? [] : [.plugin(name: "GeminiKeyPlugin")],
            ),
            module("IntegrationsTraktApi", "source/integrations/trakt/api", ["CoreStorageApi"]),
            module(
                "IntegrationsTraktImpl",
                "source/integrations/trakt/impl",
                [
                    "IntegrationsTraktApi", "DataLibraryApi", "CoreStorageApi", "SdkApi",
                    "CoreBasics", http, di,
                ],
            ),
            module(
                "IntegrationsCommonSenseApi",
                "source/integrations/commonsense/api",
                ["SdkApi", "CoreStorageApi", "SdkSession", "CoreBasics"],
            ),
            module(
                "IntegrationsCommonSenseImpl",
                "source/integrations/commonsense/impl",
                [
                    "IntegrationsCommonSenseApi", "CoreStorageApi", "SdkApi", "SdkSession",
                    "DataLibraryApi", "CoreAiApi", "CoreBasics", http, di,
                ] + (isWeb ? [] : [storage]),
            ),
            // Writes the Gemini key from local.properties or GEMINI_API_KEY into the build folder.
            .plugin(
                name: "GeminiKeyPlugin",
                capability: .buildTool(),
                path: "tools/swift/GeminiKeyPlugin",
                exclude: ["write-key.sh"],
            ),
            // Writes the Trakt keys and the Apify token from local.properties or the environment
            // into the build folder.
            .plugin(
                name: "BuildKeysPlugin",
                capability: .buildTool(),
                path: "tools/swift/BuildKeysPlugin",
                exclude: ["write-keys.sh"],
            ),
        ] + feature("Music", "source/feature/music")
        + feature(
            "CommonSense",
            "source/feature/commonsense",
            impl: [
                "CoreUILogic", "CoreBasics", "SdkSession", "IntegrationsCommonSenseApi",
                "FeatureMainApi",
            ],
        )
        + feature(
            "Search",
            "source/feature/search",
            impl: [
                "CoreUILogic", "CoreBasics", "SdkSession", "DataLibraryApi", "CoreAiApi",
                "FeatureMainApi",
            ],
        )
        + feature(
            "Details",
            "source/feature/details",
            impl: [
                "CoreUILogic", "CoreBasics", "SdkSession", "DataLibraryApi", "CoreStorageApi",
                "FeatureMainApi", "FeaturePlayerApi", "IntegrationsCommonSenseApi",
            ],
        )
        // Its platform folders are the credits of what the native render is built from: the
        // terminal has its own.
        + feature(
            "Settings",
            "source/feature/settings",
            impl: [
                "CoreUILogic", "SdkSession", "CoreStorageApi", "FeatureAccountsApi",
                "FeatureMainApi", "IntegrationsTraktApi",
            ],
            nativeOnly: platformNames,
        )
        + feature("Gallery", "source/feature/gallery", impl: ["CoreUILogic", "CoreBasics"])
        + feature(
            "Start",
            "source/feature/start",
            impl: [
                "CoreUILogic", "DataAccountApi", "SdkSession", "CoreStorageApi",
                "FeatureAccountsApi", "FeatureServerAddApi", "FeatureMainApi",
            ],
        )
        + feature(
            "Accounts",
            "source/feature/accounts",
            impl: [
                "CoreUILogic", "DataAccountApi", "CoreStorageApi", "SdkSession",
                "FeatureServerAddApi", "FeatureMainApi", "IntegrationsTraktApi",
            ],
        )
        + feature(
            "ServerAdd",
            "source/feature/serveradd",
            impl: [
                "CoreUILogic", "DataAccountApi", "SdkSession", "CoreStorageApi", "FeatureMainApi",
                "FeatureAccountsApi", "FeatureSettingsApi",
            ],
        )
        + feature(
            "Home",
            "source/feature/home",
            impl: [
                "CoreUILogic", "SdkSession", "DataLibraryApi", "FeatureMainApi", "FeatureSearchApi",
            ],
        )
        + feature(
            "Library",
            "source/feature/library",
            impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "FeatureMainApi"],
        )
        + feature(
            "Main",
            "source/feature/main",
            api: [
                "CoreUILogic", "CorePresenter", "SdkApi", "SdkSession", "DataLibraryApi",
                "FeatureAccountsApi", runtime,
            ],
            impl: [
                "CoreUILogic", "SdkSession", "DataLibraryApi", "FeatureAccountsApi",
                "FeatureHomeApi", "FeatureLibraryApi", "FeatureSearchApi", "FeatureSettingsApi",
            ]
                + (render == .native ? [isWeb ? webNavigation : navigationUI] : []),
        ) + [
            // The player: the video library only where its screen is built.
        ]
        + feature(
            "Player",
            "source/feature/player",
            api: ["CoreUILogic", "CorePresenter", "DataLibraryApi", "SdkApi", runtime],
            impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "DataEmailApi", "FeatureMainApi"]
                + (render == .native
                    ? (isWeb ? [video, videoBrowser, keyValue] : [video, videoMpv]) : []),
            // Its terminal screen knows a player that is another program by its protocols, not
            // which program.
            terminal: ["CoreOutsidePlayerApi"],
        ) + [
            module("DataEmailApi", "source/data/email/api"),
            module(
                "DataEmailImpl",
                "source/data/email/impl",
                ["DataEmailApi", "CoreStorageApi", "SdkApi", "CoreBasics", di],
            ),
            tests(
                "DataEmailTests",
                "email",
                ["DataEmailImpl", "DataEmailApi", "CoreStorageApi", "CoreStorageImpl", "SdkApi"],
            ),
            tests(
                "FeatureMusicTests",
                "music",
                ["FeatureShellFakes", "FeatureMusicImpl", "FeatureMusicApi"],
            ),
            tests(
                "FeaturePlayerTests",
                "player",
                [
                    "DataEmailApi", "FeatureShellFakes", "FeaturePlayerImpl", "FeaturePlayerApi",
                    "FeatureMainApi", "DataLibraryApi", "CoreUILogic", "CoreStorageApi",
                    "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless,
                    navigation,
                ],
            ),
            // swift-multiplatform module: new ones come above this line The platform's folder there
            // is what the native render hands in (pictures, what the device plays, its name): the
            // terminal has its own in the folder `terminal`.
            module(
                "SharedApp",
                "source/app",
                appDependencies,
                plugins: isWeb ? [] : [.plugin(name: "BuildKeysPlugin")],
                nativeOnly: ["App.swift", "Dependencies.swift", "SignedPictures.swift"]
                    + platformNames,
            ),
            // What the tests of the shell's features share.
            .target(
                name: "FeatureShellFakes",
                dependencies: [
                    "CorePresenter", "CoreNavigation", "DataLibraryApi", "CoreStorageApi", "SdkApi",
                    "SdkSession", runtime, headless, navigation,
                ],
                path: "tests/shell-fakes",
            ),
            tests("CoreUILogicTests", "ui", ["CoreUILogic", "SdkApi"]),
            tests("CorePicturesTests", "pictures", ["CorePictures"]),
            .testTarget(name: "SourceSizeTests", path: "tests/size", exclude: ["allowances.txt"]),
            tests("SdkApiTests", "sdkapi", ["SdkApi"]),
            tests("CoreStorageApiTests", "storageapi", ["CoreStorageApi", "SdkApi"]),
            tests(
                "DataAccountApiTests",
                "accountapi",
                ["DataAccountApi", "CoreStorageApi", "SdkApi"],
            ),
            tests("SdkPlexTests", "plex", ["SdkPlex", "SdkApi", http]),
            tests("SdkJellyfinTests", "jellyfin", ["SdkJellyfin", "SdkApi", http]),
            tests(
                "SdkSessionTests",
                "session",
                ["SdkSession", "SdkApi", "CoreStorageApi", "CoreStorageImpl", http],
            ),
            tests(
                "CoreStorageTests",
                "storage",
                ["CoreStorageImpl", "CoreStorageApi", "SdkApi", database, storage],
            ),
            tests(
                "DataAccountTests",
                "account",
                [
                    "DataAccountImpl", "DataAccountApi", "CoreStorageApi", "CoreStorageImpl",
                    "SdkApi", "SdkSession",
                ],
            ),
            tests(
                "DataLibraryTests",
                "library",
                [
                    "DataLibraryImpl", "DataLibraryApi", "CoreStorageApi", "CoreStorageImpl",
                    "SdkApi", "SdkSession",
                ],
            ),
            tests(
                "CorePresenterTests",
                "presenter",
                ["CorePresenter", "CoreNavigation", runtime, headless, navigation],
            ),
            tests(
                "FeatureStartTests",
                "start",
                [
                    "CoreUILogic", "FeatureStartImpl", "FeatureAccountsApi", "FeatureServerAddApi",
                    "FeatureMainApi", "FeatureStartApi", "CorePresenter", "CoreNavigation",
                    "SdkApi", "DataAccountApi", "SdkSession", "CoreStorageApi", runtime, headless,
                    navigation,
                ],
            ),
            tests(
                "FeatureAccountsTests",
                "accounts",
                [
                    "CoreUILogic", "IntegrationsTraktApi", "FeatureShellFakes", "DataAccountImpl",
                    "FeatureAccountsImpl", "FeatureMainApi", "FeatureServerAddApi",
                    "FeatureAccountsApi", "CorePresenter", "CoreNavigation", "SdkApi",
                    "DataAccountApi", "CoreStorageApi", "SdkSession", runtime, headless, navigation,
                ],
            ),
            tests(
                "FeatureServerAddTests",
                "serveradd",
                [
                    "FeatureSettingsApi", "CoreUILogic", "FeatureMainApi", "FeatureServerAddImpl",
                    "FeatureServerAddApi", "CorePresenter", "CoreNavigation", "SdkApi",
                    "DataAccountApi", "SdkSession", "CoreStorageApi", runtime, headless, navigation,
                ],
            ),
            tests(
                "FeatureHomeTests",
                "home",
                [
                    "FeatureShellFakes", "FeatureSearchApi", "FeatureHomeImpl", "FeatureHomeApi",
                    "FeatureMainApi", "FeatureAccountsApi", "DataLibraryApi", "CoreUILogic",
                    "CoreStorageApi", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession",
                    runtime, headless, navigation,
                ],
            ),
            tests(
                "FeatureLibraryTests",
                "library-feature",
                [
                    "FeatureShellFakes", "FeatureLibraryImpl", "FeatureLibraryApi",
                    "FeatureMainApi", "DataLibraryApi", "CoreUILogic", "CoreStorageApi",
                    "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless,
                    navigation,
                ],
            ),
            tests(
                "FeatureDetailsTests",
                "details",
                [
                    "IntegrationsCommonSenseApi", "FeatureShellFakes", "FeatureDetailsImpl",
                    "FeatureDetailsApi", "FeatureMainApi", "DataLibraryApi", "CoreUILogic",
                    "CoreStorageApi", "CoreStorageImpl", "CorePresenter", "CoreNavigation",
                    "SdkApi", "SdkSession", runtime, headless, navigation,
                ],
            ),
            tests(
                "FeatureSettingsTests",
                "settings",
                [
                    "FeatureShellFakes", "FeatureSettingsImpl", "FeatureSettingsApi",
                    "FeatureAccountsApi", "CoreUILogic", "CoreStorageApi", "CorePresenter",
                    "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation,
                ],
            ),
            tests(
                "FeatureGalleryTests",
                "gallery",
                ["FeatureGalleryImpl", "FeatureGalleryApi", "CoreUILogic"],
            ),
            tests(
                "CommonSenseTests",
                "commonsense",
                [
                    "IntegrationsCommonSenseApi", "IntegrationsCommonSenseImpl",
                    "FeatureCommonSenseApi", "FeatureCommonSenseImpl", "FeatureShellFakes",
                    "FeatureMainApi", "DataLibraryApi", "CoreStorageApi", "CoreStorageImpl",
                    "CoreAiApi", "CoreUILogic", "CorePresenter", "CoreNavigation", "SdkApi",
                    "SdkSession", http, storage, runtime, headless, navigation,
                ],
            ),
            tests("CoreAiTests", "ai", ["CoreAiImpl", "CoreAiApi", "SdkApi", http]),
            tests(
                "FeatureSearchTests",
                "search",
                [
                    "FeatureShellFakes", "FeatureSearchImpl", "FeatureSearchApi", "FeatureMainApi",
                    "CoreAiApi", "DataLibraryApi", "CoreUILogic", "CoreStorageApi", "CorePresenter",
                    "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation,
                ],
            ),
            tests(
                "IntegrationsTraktTests",
                "trakt",
                [
                    "IntegrationsTraktImpl", "IntegrationsTraktApi", "DataLibraryApi",
                    "CoreStorageApi", "CoreStorageImpl", "SdkApi", http,
                ],
            ),
            tests(
                "FeatureMainTests",
                "main",
                [
                    "FeatureSettingsApi", "FeatureShellFakes", "FeatureSearchApi",
                    "FeatureMainImpl", "FeatureMainApi", "FeatureHomeApi", "FeatureLibraryApi",
                    "FeatureAccountsApi", "DataLibraryApi", "CoreStorageApi", "CorePresenter",
                    "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation,
                ],
            ),
        ],
    swiftLanguageModes: [.v5],
)

// The terminal's own modules, start and tests, in place of the logic tests.
if render == .terminal {
    package.targets.removeAll { $0.type == .test || $0.name == "FeatureShellFakes" }
    package.targets += terminalTargets
    package.products = [.executable(name: "hourglass", targets: ["hourglass"])]
}

// The native starts. On Apple platforms that is the Xcode project.
switch render == .native ? platform : nil {
    case "web":
        // The screens come next: the component gallery is the first of them, and the app's own
        // logic doesn't depend on them yet.
        package.targets.removeAll {
            $0.type == .test
                || ["FeatureShellFakes", "GeminiKeyPlugin", "BuildKeysPlugin"].contains($0.name)
        }
        package.targets.append(
            .target(
                name: "CorePicturesWeb",
                dependencies: ["CorePictures", javaScript],
                path: "source/core/pictures/web",
            )
        )
        package.targets.append(
            .target(
                name: "CoreDeviceWeb",
                dependencies: [javaScript],
                path: "source/core/device/web",
            )
        )
        package.targets.append(
            .target(
                name: "CoreFontsWeb",
                dependencies: ["CoreUILogic", ui],
                path: "source/core/fonts/web",
            )
        )
        package.targets.append(
            .target(
                name: "CoreMultiplatformWeb",
                dependencies: ["SwiftMultiplatformWeb", "SwiftMultiplatformWebHaze"]
                    .map {
                        .product(name: $0, package: "swift-multiplatform-web")
                    },
                path: "source/core/multiplatform/web",
            )
        )
        package.targets.append(
            .target(
                name: "CoreGlassWeb",
                dependencies: ["SwiftMultiplatformWeb", "SwiftMultiplatformWebHaze"]
                    .map {
                        .product(name: $0, package: "swift-multiplatform-web")
                    },
                path: "source/core/multiplatform/webglass",
            )
        )
        // In place of the picture library's two modules, with its names (see the compiler flags at
        // the end of this file).
        package.targets.append(
            .target(
                name: "CoreTileWeb",
                dependencies: ["CorePictures", "CorePicturesWeb", ui, web],
                path: "source/core/pictures/tile/web",
            )
        )
        package.targets.append(
            .target(
                name: "CoreTileUIWeb",
                dependencies: ["CoreTileWeb", "CorePictures", "CorePicturesWeb", ui, runtime],
                path: "source/core/pictures/tileui/web",
            )
        )
        for target in package.targets where target.name == "SharedApp" {
            target.exclude += [
                "SignedPictures.swift", "SecureMailConnector.swift", "CommonSenseRunsFile.swift",
            ]
        }
        for target in package.targets where target.name == "IntegrationsCommonSenseImpl" {
            target.exclude += ["PreferencesCommonSenseRunStore.swift"]
        }
        package.products = [
            .executable(name: "WebProof", targets: ["WebProof"]),
            .executable(name: "WebGallery", targets: ["WebGallery"]),
            .executable(name: "WebApp", targets: ["WebApp"]),
        ]
        package.targets += [
            // The app.
            .executableTarget(
                name: "WebApp",
                dependencies: ["SharedApp", ui, web, webNavigation, runtime],
                path: "tests/web/main",
            ),
            // The component gallery as a page of its own.
            .executableTarget(
                name: "WebGallery",
                dependencies: [
                    "CoreNavigation", "CoreUI", "FeatureGalleryApi", "FeatureGalleryImpl",
                    ui, web, runtime, navigation,
                ],
                path: "tests/web/gallery",
            ),
            // tests/web/run.ts: signing in and Home, in a headless browser.
            .executableTarget(
                name: "WebProof",
                dependencies: [
                    "SharedApp", "CoreBasics", "CoreNavigation", "CorePresenter", "CoreStorageApi",
                    "CoreStorageImpl", "CoreUILogic",
                    "SdkApi", "SdkSession", "DataLibraryApi", "DataAccountApi", "CoreAiApi",
                    "DataEmailImpl",
                    "FeatureServerAddApi", "FeatureServerAddImpl", "FeatureHomeImpl",
                    "FeatureMainApi", "FeatureMainImpl",
                    "IntegrationsTraktImpl", "IntegrationsCommonSenseImpl",
                    "CorePictures", "CorePicturesWeb", "CoreFontsWeb", "CoreTileUIWeb", ui,
                    http, keyValue, web, javaScript, javaScriptEvents, headless, runtime,
                    navigation,
                ],
                path: "tests/web/app",
            ),
        ]
    case "android":
        package.products = [.library(name: "HourGlass", type: .dynamic, targets: ["AndroidApp"])]
        package.targets.append(
            .target(
                name: "AndroidApp",
                dependencies: ["SharedApp", ui],
                path: "platform/android/swift",
            )
        )
    case "linux":
        package.products = [.executable(name: "HourGlass-linux", targets: ["LinuxApp"])]
        package.targets.append(
            .executableTarget(
                name: "LinuxApp",
                dependencies: ["SharedApp", ui],
                path: "platform/linux",
            )
        )
    default: break
}

// Tests run on this computer without a phone: only they and the modules they need are built, not
// the screens. HG_TESTS=SdkPlexTests,CoreStorageTests builds and runs only those, so one module's
// unfinished work can't stop another's tests.
if isTestingLogic {
    let only = Context.environment["HG_TESTS"]
        .map { Set($0.split(separator: ",").map(String.init)) }
    package.targets.removeAll { $0.type == .test && only?.contains($0.name) == false }
    var needed: Set<String> = ["GeminiKeyPlugin"]
    var next = package.targets.filter { $0.type == .test }.map(\.name)
    while let name = next.popLast() {
        guard needed.insert(name).inserted,
            let target = package.targets.first(where: { $0.name == name })
        else { continue }
        for case .byNameItem(let dependency, _) in target.dependencies { next.append(dependency) }
    }
    package.targets.removeAll { !needed.contains($0.name) }
    package.products = []
}

// The compiler reads `import SwiftMultiplatform` as `CoreMultiplatformWeb`, the glass product as
// `CoreGlassWeb` (one module can stand for one name only), and the picture
// library's modules as the browser's stand-ins. A package's own module aliases don't reach a
// product's own target.
if isWeb {
    for target in package.targets where target.type != .plugin {
        target.swiftSettings =
            (target.swiftSettings ?? []) + [
                .unsafeFlags(
                    [
                        "SwiftMultiplatform=CoreMultiplatformWeb",
                        "SwiftMultiplatformGlass=CoreGlassWeb", "TileCore=CoreTileWeb",
                        "TileUI=CoreTileUIWeb",
                        "SwiftMultiplatformNavigationUI=SwiftMultiplatformWebNavigation",
                    ]
                    .flatMap { ["-module-alias", $0] }
                )
            ]
    }
}
