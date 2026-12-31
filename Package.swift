// swift-tools-version:6.0
import Foundation
import PackageDescription

// Hour Glass in Swift, for phones, TVs, Mac, Linux and the browser, with Swift Multiplatform. source/ is the app: every module is a folder, and what
// only one platform needs is in the module's folder android, apple, linux or web. platform/ has each platform's own project and start. The web app is
// built with COMPOSE_PLATFORM=web.
// The Kotlin app (androidTvApp, core, data, feature, integrations, sdk) stays beside it until this one can replace it.
let platform = Context.environment["COMPOSE_PLATFORM"] ?? {
    #if os(Linux)
    "linux"
    #else
    "apple"
    #endif
}()
/// `swift-multiplatform test` builds the tests and the modules they need on this computer, without the screens.
let isTestingLogic = Context.environment["COMPOSE_TESTS"] != nil || platform == "none"
let isWeb = platform == "web"
let hasScreens = !isTestingLogic
/// HG_STORES=web runs the tests on the web app's stores, kept in memory, in place of the database's.
let testsWebStores = isTestingLogic && Context.environment["HG_STORES"] == "web"
// The libraries come from GitHub; Package.resolved keeps which version, `swift package update` brings the newest. To work on them too, put their
// repos side by side and set SWIFT_MULTIPLATFORM_LOCAL to that folder.
func library(_ repo: String) -> Package.Dependency {
    Context.environment["SWIFT_MULTIPLATFORM_LOCAL"].map { .package(path: "\($0)/\(repo)") } ?? .package(url: "https://github.com/CubanAzcuy/\(repo).git", branch: "main")
}
/// `sql`: the folder has .sq and .sqm files, which GRDBSq's plugin turns into Swift. A module's folder `ui` holds its screens and is left out of the logic tests.
func module(_ name: String, _ path: String, _ dependencies: [Target.Dependency] = [], sql: Bool = false,
            plugins: [Target.PluginUsage] = []) -> Target {
    let others = ["android", "apple", "linux", "web", "windows"].filter { $0 != platform }.flatMap { [$0, "ui/\($0)"] }
    return .target(name: name, dependencies: dependencies, path: path,
                   exclude: (hasScreens ? others : ["ui"] + others).filter { FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/\(path)/\($0)") },
                   plugins: [.plugin(name: "SafeDIGenerator", package: "SafeDI")] + (sql ? [.plugin(name: "SQLCodegenPlugin", package: "grdb-sq")] : []) + plugins)
}
/// A feature is two modules. `api` is the key that opens it, for other features; `impl` is its presenter, state and events, and its screen in
/// the folder ui. Only the app depends on an `impl`.
func feature(_ name: String, _ path: String, api: [Target.Dependency] = [], impl: [Target.Dependency] = []) -> [Target] {
    [module("Feature\(name)Api", "\(path)/api", [navigation] + api),
     module("Feature\(name)Impl", "\(path)/impl", [.init(stringLiteral: "Feature\(name)Api"), "CorePresenter", "CoreNavigation", "SdkApi", runtime, di]
        + impl + (hasScreens ? ["CoreUI", ui] : []))]
}
func tests(_ name: String, _ folder: String, _ dependencies: [Target.Dependency]) -> Target {
    .testTarget(name: name, dependencies: dependencies, path: "tests/\(folder)")
}

/// The shared screens `import SwiftMultiplatform`; in a browser that name stands for `CoreMultiplatformWeb`, the web UI and its glass (see
/// the end of this file).
let ui: Target.Dependency = isWeb ? "CoreMultiplatformWeb" : .product(name: "SwiftMultiplatform", package: "swift-multiplatform")
let tvMaterial = Target.Dependency.product(name: "SwiftMultiplatformTvMaterial", package: "swift-multiplatform")
let runtime = Target.Dependency.product(name: "SwiftMultiplatformRuntime", package: "swift-multiplatform")
let headless = Target.Dependency.product(name: "SwiftMultiplatformMolecule", package: "swift-multiplatform")       // a presenter without a screen, for tests
let http = Target.Dependency.product(name: "SwiftMultiplatformHttp", package: "swift-multiplatform-http")
let udp = Target.Dependency.product(name: "SwiftMultiplatformUdp", package: "swift-multiplatform-udp")       // finding servers on the local network
let storage = Target.Dependency.product(name: "SwiftMultiplatformStorage", package: "swift-multiplatform-storage")
let database = Target.Dependency.product(name: "GRDBSq", package: "grdb-sq")
let di = Target.Dependency.product(name: "SafeDI", package: "SafeDI")       // it checks the tree of dependencies and writes the code that makes it
let navigation = Target.Dependency.product(name: "SwiftMultiplatformNavigation", package: "swift-multiplatform-navigation")
let navigationUI = Target.Dependency.product(name: "SwiftMultiplatformNavigationUI", package: "swift-multiplatform-navigation")
let images = Target.Dependency.product(name: "TileUI", package: "tile")
let imageLoading = Target.Dependency.product(name: "TileCore", package: "tile")
let video = Target.Dependency.product(name: "SwiftMultiplatformVideo", package: "swift-multiplatform-video")
// The page's half of the video library: a video element with hls.js.
let videoBrowser = Target.Dependency.product(name: "SwiftMultiplatformVideoBrowser", package: "swift-multiplatform-video")
// What a browser has in their place.
let keyValue = Target.Dependency.product(name: "SwiftMultiplatformKeyValue", package: "swift-multiplatform-storage")
let web = Target.Dependency.product(name: "SwiftMultiplatformWebBrowser", package: "swift-multiplatform-web")
let keyValueIndexedDB = Target.Dependency.product(name: "SwiftMultiplatformKeyValueIndexedDB", package: "swift-multiplatform-storage")
let webNavigation = Target.Dependency.product(name: "SwiftMultiplatformWebNavigation", package: "swift-multiplatform-web")
let javaScript = Target.Dependency.product(name: "JavaScriptKit", package: "JavaScriptKit")
let javaScriptEvents = Target.Dependency.product(name: "JavaScriptEventLoop", package: "JavaScriptKit")
/// Foundation as the shared code uses it (`Data`, the JSON coders, dates, locks). A web app can't have all of Foundation, whose ICU data is tens of
/// MB: the folder web has FoundationEssentials and the browser's own `Intl`.
let basics = Target.target(name: "CoreBasics", dependencies: isWeb ? [javaScript, keyValue] : [], path: "source/core/basics",
                           exclude: [isWeb ? "foundation" : "web"])
/// The stores without a database: in a web page the browser keeps them.
let webStoresDependencies: [Target.Dependency] = ["CoreStorageApi", "SdkApi", "CoreBasics", keyValue, di]
/// The database's stores, or the web's: the same module name, so that the app above them is the same.
let storageImpl: Target = isWeb ? module("CoreStorageImpl", "source/core/storage/web", webStoresDependencies)
    : testsWebStores ? .target(name: "CoreStorageImpl", dependencies: webStoresDependencies, path: "source/core/storage", exclude: ["api", "impl"],
                               sources: ["web", "web-test-names"], plugins: [.plugin(name: "SafeDIGenerator", package: "SafeDI")])
    : module("CoreStorageImpl", "source/core/storage/impl", ["CoreStorageApi", "SdkApi", "CoreBasics", database, storage, runtime, di], sql: true)

let package = Package(
    name: "HourGlass",
    platforms: [.iOS("17.4"), .tvOS("17.4"), .macOS("14.4")],          // 17.4 and 14.4 are the video library's
    products: [.library(name: "SharedApp", targets: ["SharedApp"])],        // for the Xcode project in platform/ios
    dependencies: [library("swift-multiplatform"), library("swift-multiplatform-navigation"), library("swift-multiplatform-http"), library("swift-multiplatform-udp"),
                   library("swift-multiplatform-storage"), .package(url: "https://github.com/dfed/SafeDI.git", from: "2.4.6")]
        // No database or picture loader in a browser; the video library has a web half of its own.
        + (isWeb ? [library("swift-multiplatform-web"), library("swift-multiplatform-video"), .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", .upToNextMinor(from: "0.65.0"))]
                 : [library("grdb-sq"), library("tile"), library("swift-multiplatform-video")]),
    targets: [
        basics,
        module("CoreNavigation", "source/core/navigation", [navigation]),
        module("CorePresenter", "source/core/presenter", ["CoreNavigation", "CoreBasics", navigation, runtime, di]),
        module("CoreUILogic", "source/core/uilogic", ["SdkApi", "CoreBasics"]),
        // In a browser there is no TV material, and no picture loader: `CorePictures` has the browser fetch them.
        module("CoreUI", "source/core/ui", ["CoreBasics", "CoreUILogic", "CorePresenter", "SdkApi", ui, runtime]
            + (isWeb ? ["CorePictures", "CorePicturesWeb", "CoreDeviceWeb", "CoreFontsWeb", "CoreTileWeb", "CoreTileUIWeb"] : [tvMaterial, images])),
        .target(name: "CorePictures", path: "source/core/pictures/api"),
        module("SdkApi", "source/sdk/api"),
        module("SdkPlex", "source/sdk/plex", ["SdkApi", "CoreBasics", http, di]),
        module("SdkJellyfin", "source/sdk/jellyfin", ["SdkApi", "CoreBasics", http, udp, di]),
        module("CoreStorageApi", "source/core/storage/api", ["SdkApi"]),
        storageImpl,
        module("SdkSession", "source/sdk/session", ["SdkApi", "SdkPlex", "SdkJellyfin", "CoreStorageApi", http, di]),
        module("DataAccountApi", "source/data/account/api", ["SdkApi", "CoreStorageApi"]),
        module("DataAccountImpl", "source/data/account/impl", ["DataAccountApi", "CoreStorageApi", "SdkApi", "SdkSession", "CoreBasics", di]),
        module("DataLibraryApi", "source/data/library/api", ["SdkApi", "CoreStorageApi", "SdkSession"]),
        module("DataLibraryImpl", "source/data/library/impl", ["DataLibraryApi", "CoreStorageApi", "SdkApi", "SdkSession", "CoreBasics", di]),
        module("CoreAiApi", "source/core/ai/api"),
        // A web build gets no key from the computer that builds it: no plugin writes one in (see the folder web).
        module("CoreAiImpl", "source/core/ai/impl", ["CoreAiApi", "SdkApi", "CoreBasics", http, di], plugins: isWeb ? [] : [.plugin(name: "GeminiKeyPlugin")]),
        module("IntegrationsTraktApi", "source/integrations/trakt/api", ["CoreStorageApi"]),
        module("IntegrationsTraktImpl", "source/integrations/trakt/impl", ["IntegrationsTraktApi", "DataLibraryApi", "CoreStorageApi", "SdkApi", "CoreBasics", http, di]),
        module("IntegrationsCommonSenseApi", "source/integrations/commonsense/api", ["SdkApi", "CoreStorageApi", "SdkSession", "CoreBasics"]),
        module("IntegrationsCommonSenseImpl", "source/integrations/commonsense/impl", ["IntegrationsCommonSenseApi", "CoreStorageApi", "SdkApi", "SdkSession", "DataLibraryApi", "CoreAiApi", "CoreBasics", http, di] + (isWeb ? [] : [storage])),
        // Writes the Gemini key from local.properties or GEMINI_API_KEY into the build folder.
        .plugin(name: "GeminiKeyPlugin", capability: .buildTool(), path: "tools/swift/GeminiKeyPlugin", exclude: ["write-key.sh"]),
        // Writes the Trakt keys and the Apify token from local.properties or the environment into the build folder.
        .plugin(name: "BuildKeysPlugin", capability: .buildTool(), path: "tools/swift/BuildKeysPlugin", exclude: ["write-keys.sh"]),
    ] + feature("Music", "source/feature/music")
      + feature("CommonSense", "source/feature/commonsense", impl: ["CoreUILogic", "CoreBasics", "SdkSession", "IntegrationsCommonSenseApi", "FeatureMainApi"])
      + feature("Search", "source/feature/search",
                impl: ["CoreUILogic", "CoreBasics", "SdkSession", "DataLibraryApi", "CoreAiApi", "FeatureMainApi"])
      + feature("Details", "source/feature/details",
                impl: ["CoreUILogic", "CoreBasics", "SdkSession", "DataLibraryApi", "CoreStorageApi", "FeatureMainApi", "FeaturePlayerApi", "IntegrationsCommonSenseApi"])
      + feature("Settings", "source/feature/settings", impl: ["CoreUILogic", "SdkSession", "CoreStorageApi", "FeatureAccountsApi", "FeatureMainApi", "IntegrationsTraktApi"])
      + feature("Gallery", "source/feature/gallery", impl: ["CoreUILogic", "CoreBasics"])
      + feature("Start", "source/feature/start", impl: ["CoreUILogic", "DataAccountApi", "SdkSession", "CoreStorageApi", "FeatureAccountsApi", "FeatureServerAddApi", "FeatureMainApi"])
      + feature("Accounts", "source/feature/accounts", impl: ["CoreUILogic", "DataAccountApi", "CoreStorageApi", "SdkSession", "FeatureServerAddApi", "FeatureMainApi", "IntegrationsTraktApi"])
      + feature("ServerAdd", "source/feature/serveradd", impl: ["CoreUILogic", "DataAccountApi", "SdkSession", "CoreStorageApi", "FeatureMainApi", "FeatureAccountsApi", "FeatureSettingsApi"])
      + feature("Home", "source/feature/home", impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "FeatureMainApi", "FeatureSearchApi"])
      + feature("Library", "source/feature/library", impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "FeatureMainApi"])
      + feature("Main", "source/feature/main",
                api: ["CoreUILogic", "CorePresenter", "SdkApi", "SdkSession", "DataLibraryApi", "FeatureAccountsApi", runtime],
                impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "FeatureAccountsApi", "FeatureHomeApi", "FeatureLibraryApi", "FeatureSearchApi", "FeatureSettingsApi"]
                    + (hasScreens ? [isWeb ? webNavigation : navigationUI] : [])) + [
        // The player: the video library only where its screen is built.
      ] + feature("Player", "source/feature/player", api: ["CoreUILogic", "CorePresenter", "DataLibraryApi", "SdkApi", runtime],
                  impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "DataEmailApi", "FeatureMainApi"] + (hasScreens ? (isWeb ? [video, videoBrowser, keyValue] : [video]) : [])) + [
        module("DataEmailApi", "source/data/email/api"),
        module("DataEmailImpl", "source/data/email/impl", ["DataEmailApi", "CoreStorageApi", "SdkApi", "CoreBasics", di]),
        tests("DataEmailTests", "email", ["DataEmailImpl", "DataEmailApi", "CoreStorageApi", "CoreStorageImpl", "SdkApi"]),
        tests("FeatureMusicTests", "music", ["FeatureShellFakes", "FeatureMusicImpl", "FeatureMusicApi"]),
        tests("FeaturePlayerTests", "player", ["DataEmailApi", "FeatureShellFakes", "FeaturePlayerImpl", "FeaturePlayerApi", "FeatureMainApi", "DataLibraryApi", "CoreUILogic", "CoreStorageApi", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation]),
        // swift-multiplatform module: new ones come above this line
        module("SharedApp", "source/app", ["CoreNavigation", "CorePresenter", "CoreUILogic", "SdkApi", "SdkPlex", "SdkJellyfin", "SdkSession",
                                             "CoreStorageApi", "CoreStorageImpl", "DataAccountApi", "DataAccountImpl", "DataLibraryApi", "DataLibraryImpl",
                                             "FeatureStartApi", "FeatureStartImpl", "FeatureAccountsApi", "FeatureAccountsImpl",
                                             "FeatureServerAddApi", "FeatureServerAddImpl", "FeatureHomeApi", "FeatureHomeImpl",
                                             "FeatureLibraryApi", "FeatureLibraryImpl", "FeatureMainApi", "FeatureMainImpl",
                                             "FeatureDetailsApi", "FeatureDetailsImpl",
                                             "FeatureSearchApi", "FeatureSearchImpl", "CoreAiApi", "CoreAiImpl",
                                             "FeaturePlayerApi", "FeaturePlayerImpl",
                                             "DataEmailApi", "DataEmailImpl", "FeatureMusicApi", "FeatureMusicImpl",
                                             "IntegrationsTraktApi", "IntegrationsTraktImpl", "IntegrationsCommonSenseApi", "IntegrationsCommonSenseImpl",
                                             "FeatureSettingsApi", "FeatureSettingsImpl", "FeatureCommonSenseApi", "FeatureCommonSenseImpl",
                                             "FeatureGalleryApi", "FeatureGalleryImpl",
                                             "CoreBasics", runtime, http, di, navigation]
                                           + (isWeb ? [keyValue, keyValueIndexedDB, javaScript, web, "CorePictures", "CorePicturesWeb", "CoreUI", ui, webNavigation] : ["CoreUI", ui, tvMaterial, storage, navigationUI, images, imageLoading])
                                           // For what the device plays (`DeviceMedia`).
                                           + (hasScreens ? (isWeb ? [video, videoBrowser] : [video]) : []),
               plugins: isWeb ? [] : [.plugin(name: "BuildKeysPlugin")]),
        // What the tests of the shell's features share.
        .target(name: "FeatureShellFakes", dependencies: ["CorePresenter", "CoreNavigation", "DataLibraryApi", "CoreStorageApi", "SdkApi", "SdkSession", runtime, headless, navigation], path: "tests/shell-fakes"),
        tests("CoreUILogicTests", "ui", ["CoreUILogic", "SdkApi"]),
        tests("CorePicturesTests", "pictures", ["CorePictures"]),
        .testTarget(name: "SourceSizeTests", path: "tests/size", exclude: ["allowances.txt"]),
        tests("SdkApiTests", "sdkapi", ["SdkApi"]),
        tests("CoreStorageApiTests", "storageapi", ["CoreStorageApi", "SdkApi"]),
        tests("DataAccountApiTests", "accountapi", ["DataAccountApi", "CoreStorageApi", "SdkApi"]),
        tests("SdkPlexTests", "plex", ["SdkPlex", "SdkApi", http]),
        tests("SdkJellyfinTests", "jellyfin", ["SdkJellyfin", "SdkApi", http]),
        tests("SdkSessionTests", "session", ["SdkSession", "SdkApi", "CoreStorageApi", "CoreStorageImpl", http]),
        tests("CoreStorageTests", "storage", ["CoreStorageImpl", "CoreStorageApi", "SdkApi", database, storage]),
        tests("DataAccountTests", "account", ["DataAccountImpl", "DataAccountApi", "CoreStorageApi", "CoreStorageImpl", "SdkApi", "SdkSession"]),
        tests("DataLibraryTests", "library", ["DataLibraryImpl", "DataLibraryApi", "CoreStorageApi", "CoreStorageImpl", "SdkApi", "SdkSession"]),
        tests("CorePresenterTests", "presenter", ["CorePresenter", "CoreNavigation", runtime, headless, navigation]),
        tests("FeatureStartTests", "start", ["CoreUILogic", "FeatureStartImpl", "FeatureAccountsApi", "FeatureServerAddApi", "FeatureMainApi", "FeatureStartApi", "CorePresenter", "CoreNavigation", "SdkApi", "DataAccountApi", "SdkSession", "CoreStorageApi", runtime, headless, navigation]),
        tests("FeatureAccountsTests", "accounts", ["CoreUILogic", "IntegrationsTraktApi", "FeatureShellFakes", "DataAccountImpl", "FeatureAccountsImpl", "FeatureMainApi", "FeatureServerAddApi", "FeatureAccountsApi", "CorePresenter", "CoreNavigation", "SdkApi", "DataAccountApi", "CoreStorageApi", "SdkSession", runtime, headless, navigation]),
        tests("FeatureServerAddTests", "serveradd", ["FeatureSettingsApi", "CoreUILogic", "FeatureMainApi", "FeatureServerAddImpl", "FeatureServerAddApi", "CorePresenter", "CoreNavigation", "SdkApi", "DataAccountApi", "SdkSession", "CoreStorageApi", runtime, headless, navigation]),
        tests("FeatureHomeTests", "home", ["FeatureShellFakes", "FeatureSearchApi", "FeatureHomeImpl", "FeatureHomeApi", "FeatureMainApi", "FeatureAccountsApi", "DataLibraryApi", "CoreUILogic", "CoreStorageApi", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation]),
        tests("FeatureLibraryTests", "library-feature", ["FeatureShellFakes", "FeatureLibraryImpl", "FeatureLibraryApi", "FeatureMainApi", "DataLibraryApi", "CoreUILogic", "CoreStorageApi", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation]),
        tests("FeatureDetailsTests", "details", ["IntegrationsCommonSenseApi", "FeatureShellFakes", "FeatureDetailsImpl", "FeatureDetailsApi", "FeatureMainApi", "DataLibraryApi", "CoreUILogic", "CoreStorageApi", "CoreStorageImpl", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation]),
        tests("FeatureSettingsTests", "settings", ["FeatureShellFakes", "FeatureSettingsImpl", "FeatureSettingsApi", "FeatureAccountsApi", "CoreUILogic", "CoreStorageApi", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation]),
        tests("FeatureGalleryTests", "gallery", ["FeatureGalleryImpl", "FeatureGalleryApi", "CoreUILogic"]),
        tests("CommonSenseTests", "commonsense", ["IntegrationsCommonSenseApi", "IntegrationsCommonSenseImpl", "FeatureCommonSenseApi", "FeatureCommonSenseImpl", "FeatureShellFakes", "FeatureMainApi", "DataLibraryApi", "CoreStorageApi", "CoreStorageImpl", "CoreAiApi", "CoreUILogic", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", http, storage, runtime, headless, navigation]),
        tests("CoreAiTests", "ai", ["CoreAiImpl", "CoreAiApi", "SdkApi", http]),
        tests("FeatureSearchTests", "search", ["FeatureShellFakes", "FeatureSearchImpl", "FeatureSearchApi", "FeatureMainApi", "CoreAiApi", "DataLibraryApi", "CoreUILogic", "CoreStorageApi", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation]),
        tests("IntegrationsTraktTests", "trakt", ["IntegrationsTraktImpl", "IntegrationsTraktApi", "DataLibraryApi", "CoreStorageApi", "CoreStorageImpl", "SdkApi", http]),
        tests("FeatureMainTests", "main", ["FeatureSettingsApi", "FeatureShellFakes", "FeatureSearchApi", "FeatureMainImpl", "FeatureMainApi", "FeatureHomeApi", "FeatureLibraryApi", "FeatureAccountsApi", "DataLibraryApi", "CoreStorageApi", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation]),
    ],
    swiftLanguageModes: [.v5]
)

// What only the database's tests need, or only the web stores'.
for target in package.targets where target.name == "CoreStorageTests" && testsWebStores {
    target.exclude += ["sql"]
}

// The starts. On Apple platforms that is the Xcode project.
switch platform {
case "web":
    // The screens come next: the component gallery is the first of them, and the app's own logic doesn't depend on them yet.
    package.targets.removeAll { $0.type == .test || ["FeatureShellFakes", "GeminiKeyPlugin", "BuildKeysPlugin"].contains($0.name) }
    package.targets.append(.target(name: "CorePicturesWeb", dependencies: ["CorePictures", javaScript], path: "source/core/pictures/web"))
    package.targets.append(.target(name: "CoreDeviceWeb", dependencies: [javaScript], path: "source/core/device/web"))
    package.targets.append(.target(name: "CoreFontsWeb", dependencies: ["CoreUILogic", ui], path: "source/core/fonts/web"))
    package.targets.append(.target(name: "CoreMultiplatformWeb", dependencies: ["SwiftMultiplatformWeb", "SwiftMultiplatformWebHaze"].map {
        .product(name: $0, package: "swift-multiplatform-web")
    }, path: "source/core/multiplatform/web"))
    // In place of the picture library's two modules, with its names (see the compiler flags at the end of this file).
    package.targets.append(.target(name: "CoreTileWeb", dependencies: ["CorePictures", "CorePicturesWeb", ui, web], path: "source/core/pictures/tile/web"))
    package.targets.append(.target(name: "CoreTileUIWeb", dependencies: ["CoreTileWeb", "CorePictures", "CorePicturesWeb", ui, runtime],
                                   path: "source/core/pictures/tileui/web"))
    for target in package.targets where target.name == "SharedApp" {
        target.exclude += ["SignedPictures.swift", "SecureMailConnector.swift", "CommonSenseRunsFile.swift"]
    }
    for target in package.targets where target.name == "IntegrationsCommonSenseImpl" { target.exclude += ["PreferencesCommonSenseRunStore.swift"] }
    package.products = [.executable(name: "WebProof", targets: ["WebProof"]), .executable(name: "WebGallery", targets: ["WebGallery"]),
                        .executable(name: "WebApp", targets: ["WebApp"])]
    package.targets += [
        // The app.
        .executableTarget(name: "WebApp", dependencies: ["SharedApp", ui, web, webNavigation, runtime], path: "tests/web/main"),
        // The component gallery as a page of its own.
        .executableTarget(name: "WebGallery", dependencies: ["CoreNavigation", "CoreUI", "FeatureGalleryApi", "FeatureGalleryImpl",
                                                             ui, web, runtime, navigation], path: "tests/web/gallery"),
        // tests/web/run.ts: signing in and Home, in a headless browser.
        .executableTarget(name: "WebProof", dependencies: ["SharedApp", "CoreBasics", "CoreNavigation", "CorePresenter", "CoreStorageApi", "CoreStorageImpl", "CoreUILogic",
                                                           "SdkApi", "SdkSession", "DataLibraryApi", "DataAccountApi", "CoreAiApi", "DataEmailImpl",
                                                           "FeatureServerAddApi", "FeatureServerAddImpl", "FeatureHomeImpl", "FeatureMainApi", "FeatureMainImpl",
                                                           "IntegrationsTraktImpl", "IntegrationsCommonSenseImpl",
                                                           "CorePictures", "CorePicturesWeb", "CoreFontsWeb", "CoreTileUIWeb", ui,
                                                           http, keyValue, web, javaScript, javaScriptEvents, headless, runtime, navigation], path: "tests/web/app"),
    ]
case "android":
    package.products = [.library(name: "HourGlass", type: .dynamic, targets: ["AndroidApp"])]
    package.targets.append(.target(name: "AndroidApp", dependencies: ["SharedApp", ui], path: "platform/android/swift"))
case "linux":
    package.products = [.executable(name: "HourGlass-linux", targets: ["LinuxApp"])]
    package.targets.append(.executableTarget(name: "LinuxApp", dependencies: ["SharedApp", ui], path: "platform/linux"))
default: break
}

// Tests run on this computer without a phone: only they and the modules they need are built, not the screens.
// HG_TESTS=SdkPlexTests,CoreStorageTests builds and runs only those, so one module's unfinished work can't stop another's tests.
if isTestingLogic {
    let only = Context.environment["HG_TESTS"].map { Set($0.split(separator: ",").map(String.init)) }
    package.targets.removeAll { $0.type == .test && only != nil && !only!.contains($0.name) }
    var needed: Set<String> = ["GeminiKeyPlugin"], next = package.targets.filter { $0.type == .test }.map(\.name)
    while let name = next.popLast() {
        guard needed.insert(name).inserted, let target = package.targets.first(where: { $0.name == name }) else { continue }
        for case .byNameItem(let dependency, _) in target.dependencies { next.append(dependency) }
    }
    package.targets.removeAll { !needed.contains($0.name) }
    package.products = []
}

// The compiler reads `import SwiftMultiplatform` as `CoreMultiplatformWeb`, and the picture library's modules as the browser's stand-ins. A
// package's own module aliases don't reach a product's own target.
if isWeb {
    for target in package.targets where target.type != .plugin {
        target.swiftSettings = (target.swiftSettings ?? []) + [.unsafeFlags(["SwiftMultiplatform=CoreMultiplatformWeb", "TileCore=CoreTileWeb", "TileUI=CoreTileUIWeb",
            "SwiftMultiplatformNavigationUI=SwiftMultiplatformWebNavigation"]
            .flatMap { ["-module-alias", $0] })]
    }
}
