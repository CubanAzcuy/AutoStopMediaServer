// swift-tools-version:6.0
import Foundation
import PackageDescription

// Hour Glass in Swift, for phones, TVs, Mac and Linux, with Swift Multiplatform. source/ is the app: every module is a folder, and what only one
// platform needs is in the module's folder android, apple or linux. platform/ has each platform's own project and start.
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
/// COMPOSE_PLATFORM=terminal: the same presenters and stores behind screens of text, as the command `hourglass`. Like the logic tests it has none
/// of the `ui` folders, CoreUI, pictures or video; its own screens and start are in source/app/terminal and platform/terminal.
let isTerminal = platform == "terminal"
/// Without the screens that SwiftMultiplatform's UI library draws.
let hasNoScreens = isTestingLogic || isTerminal
// The libraries come from GitHub; Package.resolved keeps which version, `swift package update` brings the newest. To work on them too, put their
// repos side by side and set SWIFT_MULTIPLATFORM_LOCAL to that folder.
func library(_ repo: String) -> Package.Dependency {
    Context.environment["SWIFT_MULTIPLATFORM_LOCAL"].map { .package(path: "\($0)/\(repo)") } ?? .package(url: "https://github.com/CubanAzcuy/\(repo).git", branch: "main")
}
/// `sql`: the folder has .sq and .sqm files, which GRDBSq's plugin turns into Swift. A module's folder `ui` holds its screens and is left out of the logic tests.
func module(_ name: String, _ path: String, _ dependencies: [Target.Dependency] = [], sql: Bool = false,
            plugins: [Target.PluginUsage] = []) -> Target {
    let others = ["android", "apple", "linux", "windows", "terminal"].filter { $0 != platform }.flatMap { [$0, "ui/\($0)"] }
    return .target(name: name, dependencies: dependencies, path: path,
                   exclude: (hasNoScreens ? ["ui"] + others : others).filter { FileManager.default.fileExists(atPath: "\(Context.packageDirectory)/\(path)/\($0)") },
                   plugins: [.plugin(name: "SafeDIGenerator", package: "SafeDI")] + (sql ? [.plugin(name: "SQLCodegenPlugin", package: "grdb-sq")] : []) + plugins)
}
/// A feature is two modules. `api` is the key that opens it, for other features; `impl` is its presenter, state and events, and its screen in
/// the folder ui. Only the app depends on an `impl`.
func feature(_ name: String, _ path: String, api: [Target.Dependency] = [], impl: [Target.Dependency] = []) -> [Target] {
    [module("Feature\(name)Api", "\(path)/api", [navigation] + api),
     module("Feature\(name)Impl", "\(path)/impl", [.init(stringLiteral: "Feature\(name)Api"), "CorePresenter", "CoreNavigation", "SdkApi", runtime, di]
        + impl + (hasNoScreens ? [] : ["CoreUI", ui]))]
}
func tests(_ name: String, _ folder: String, _ dependencies: [Target.Dependency]) -> Target {
    .testTarget(name: name, dependencies: dependencies, path: "tests/\(folder)")
}

let ui = Target.Dependency.product(name: "SwiftMultiplatform", package: "swift-multiplatform")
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

let package = Package(
    name: "HourGlass",
    platforms: [.iOS("17.4"), .tvOS("17.4"), .macOS("14.4")],          // 17.4 and 14.4 are the video library's
    products: [.library(name: "SharedApp", targets: ["SharedApp"])],        // for the Xcode project in platform/ios
    dependencies: [library("swift-multiplatform"), library("swift-multiplatform-navigation"), library("swift-multiplatform-http"), library("swift-multiplatform-udp"),
                   library("swift-multiplatform-storage"), library("grdb-sq"), library("tile"),
                   library("swift-multiplatform-video"),
                   .package(url: "https://github.com/dfed/SafeDI.git", from: "2.4.6")],
    targets: [
        module("CoreNavigation", "source/core/navigation", [navigation]),
        module("CorePresenter", "source/core/presenter", ["CoreNavigation", navigation, runtime, di]),
        module("CoreUILogic", "source/core/uilogic", ["SdkApi"]),
        module("CoreUI", "source/core/ui", ["CoreUILogic", "CorePresenter", "SdkApi", ui, tvMaterial, runtime, images]),
        module("SdkApi", "source/sdk/api"),
        module("SdkPlex", "source/sdk/plex", ["SdkApi", http, di]),
        module("SdkJellyfin", "source/sdk/jellyfin", ["SdkApi", http, udp, di]),
        module("CoreStorageApi", "source/core/storage/api", ["SdkApi"]),
        module("CoreStorageImpl", "source/core/storage/impl", ["CoreStorageApi", "SdkApi", database, storage, runtime, di], sql: true),
        module("SdkSession", "source/sdk/session", ["SdkApi", "SdkPlex", "SdkJellyfin", "CoreStorageApi", http, di]),
        module("DataAccountApi", "source/data/account/api", ["SdkApi", "CoreStorageApi"]),
        module("DataAccountImpl", "source/data/account/impl", ["DataAccountApi", "CoreStorageApi", "SdkApi", "SdkSession", di]),
        module("DataLibraryApi", "source/data/library/api", ["SdkApi", "CoreStorageApi", "SdkSession"]),
        module("DataLibraryImpl", "source/data/library/impl", ["DataLibraryApi", "CoreStorageApi", "SdkApi", "SdkSession", di]),
        module("CoreAiApi", "source/core/ai/api"),
        module("CoreAiImpl", "source/core/ai/impl", ["CoreAiApi", "SdkApi", http, di], plugins: [.plugin(name: "GeminiKeyPlugin")]),
        module("IntegrationsTraktApi", "source/integrations/trakt/api", ["CoreStorageApi"]),
        module("IntegrationsTraktImpl", "source/integrations/trakt/impl", ["IntegrationsTraktApi", "DataLibraryApi", "CoreStorageApi", "SdkApi", http, di]),
        module("IntegrationsCommonSenseApi", "source/integrations/commonsense/api", ["SdkApi", "CoreStorageApi", "SdkSession"]),
        module("IntegrationsCommonSenseImpl", "source/integrations/commonsense/impl", ["IntegrationsCommonSenseApi", "CoreStorageApi", "SdkApi", "SdkSession", "DataLibraryApi", "CoreAiApi", http, storage, di]),
        // Writes the Gemini key from local.properties or GEMINI_API_KEY into the build folder.
        .plugin(name: "GeminiKeyPlugin", capability: .buildTool(), path: "tools/swift/GeminiKeyPlugin", exclude: ["write-key.sh"]),
        // Writes the Trakt keys and the Apify token from local.properties or the environment into the build folder.
        .plugin(name: "BuildKeysPlugin", capability: .buildTool(), path: "tools/swift/BuildKeysPlugin", exclude: ["write-keys.sh"]),
    ] + feature("Music", "source/feature/music")
      + feature("CommonSense", "source/feature/commonsense", impl: ["CoreUILogic", "SdkSession", "IntegrationsCommonSenseApi", "FeatureMainApi"])
      + feature("Search", "source/feature/search",
                impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "CoreAiApi", "FeatureMainApi"])
      + feature("Details", "source/feature/details",
                impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "CoreStorageApi", "FeatureMainApi", "FeaturePlayerApi", "IntegrationsCommonSenseApi"])
      + feature("Settings", "source/feature/settings", impl: ["CoreUILogic", "SdkSession", "CoreStorageApi", "FeatureAccountsApi", "FeatureMainApi", "IntegrationsTraktApi"])
      + feature("Gallery", "source/feature/gallery", impl: ["CoreUILogic"])
      + feature("Start", "source/feature/start", impl: ["CoreUILogic", "DataAccountApi", "SdkSession", "CoreStorageApi", "FeatureAccountsApi", "FeatureServerAddApi", "FeatureMainApi"])
      + feature("Accounts", "source/feature/accounts", impl: ["CoreUILogic", "DataAccountApi", "CoreStorageApi", "SdkSession", "FeatureServerAddApi", "FeatureMainApi", "IntegrationsTraktApi"])
      + feature("ServerAdd", "source/feature/serveradd", impl: ["CoreUILogic", "DataAccountApi", "SdkSession", "CoreStorageApi", "FeatureMainApi", "FeatureAccountsApi", "FeatureSettingsApi"])
      + feature("Home", "source/feature/home", impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "FeatureMainApi", "FeatureSearchApi"])
      + feature("Library", "source/feature/library", impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "FeatureMainApi"])
      + feature("Main", "source/feature/main",
                api: ["CoreUILogic", "CorePresenter", "SdkApi", "SdkSession", "DataLibraryApi", "FeatureAccountsApi", runtime],
                impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "FeatureAccountsApi", "FeatureHomeApi", "FeatureLibraryApi", "FeatureSearchApi", "FeatureSettingsApi"]
                    + (hasNoScreens ? [] : [navigationUI])) + [
        // The player: the video library only where its screen is built.
      ] + feature("Player", "source/feature/player", api: ["CoreUILogic", "CorePresenter", "DataLibraryApi", "SdkApi", runtime],
                  impl: ["CoreUILogic", "SdkSession", "DataLibraryApi", "DataEmailApi", "FeatureMainApi"] + (hasNoScreens ? [] : [video])) + [
        module("DataEmailApi", "source/data/email/api"),
        module("DataEmailImpl", "source/data/email/impl", ["DataEmailApi", "CoreStorageApi", "SdkApi", di]),
        tests("DataEmailTests", "email", ["DataEmailImpl", "DataEmailApi", "CoreStorageApi", "CoreStorageImpl", "SdkApi"]),
        tests("FeatureMusicTests", "music", ["FeatureShellFakes", "FeatureMusicImpl", "FeatureMusicApi"]),
        tests("FeaturePlayerTests", "player", ["DataEmailApi", "FeatureShellFakes", "FeaturePlayerImpl", "FeaturePlayerApi", "FeatureMainApi", "DataLibraryApi", "CoreUILogic", "CoreStorageApi", "CorePresenter", "CoreNavigation", "SdkApi", "SdkSession", runtime, headless, navigation]),
        // swift-multiplatform module: new ones come above this line
        module("SharedApp", "source/app", ["CoreNavigation", "CorePresenter", "CoreUI", "CoreUILogic", "SdkApi", "SdkPlex", "SdkJellyfin", "SdkSession",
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
                                             ui, tvMaterial, runtime, http, storage, di, navigation, navigationUI, images, imageLoading]
                                           // For what the device plays (`DeviceMedia`).
                                           + (hasNoScreens ? [] : [video]),
               plugins: [.plugin(name: "BuildKeysPlugin")]),
        // What the tests of the shell's features share.
        .target(name: "FeatureShellFakes", dependencies: ["CorePresenter", "CoreNavigation", "DataLibraryApi", "CoreStorageApi", "SdkApi", "SdkSession", runtime, headless, navigation], path: "tests/shell-fakes"),
        tests("CoreUILogicTests", "ui", ["CoreUILogic", "SdkApi"]),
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

// The starts. On Apple platforms that is the Xcode project.
switch platform {
case "android":
    package.products = [.library(name: "HourGlass", type: .dynamic, targets: ["AndroidApp"])]
    package.targets.append(.target(name: "AndroidApp", dependencies: ["SharedApp", ui], path: "platform/android/swift"))
case "linux":
    package.products = [.executable(name: "HourGlass-linux", targets: ["LinuxApp"])]
    package.targets.append(.executableTarget(name: "LinuxApp", dependencies: ["SharedApp", ui], path: "platform/linux"))
case "terminal":
    // `hourglass`: the app in a terminal. SharedApp is the same tree of dependencies with the terminal's own screens over it; what draws with
    // the UI library (App.swift, the pictures) and the desktop app's place for its database (Dependencies.swift) are left out.
    let terminal = Target.Dependency.product(name: "SwiftMultiplatformTerminal", package: "swift-multiplatform-terminal")
    let drawn: Set<String> = ["CoreUI", "SwiftMultiplatform", "SwiftMultiplatformTvMaterial", "SwiftMultiplatformNavigationUI", "TileUI", "TileCore"]
    package.dependencies.append(library("swift-multiplatform-terminal"))
    package.products = [.executable(name: "hourglass", targets: ["hourglass"])]
    let shared = package.targets.first { $0.name == "SharedApp" }!
    shared.dependencies = shared.dependencies.filter { dependency in
        switch dependency {
        case .byNameItem(let name, _): !drawn.contains(name)
        case .productItem(let name, _, _, _): !drawn.contains(name)
        default: true
        }
    } + [terminal]
    shared.exclude += ["App.swift", "Dependencies.swift", "SignedPictures.swift"]
    package.targets.removeAll { $0.type == .test || ["CoreUI", "FeatureShellFakes"].contains($0.name) }
    // What differs between a Mac, Linux and Windows is behind CoreHostApi's protocols; CoreHostImpl has one folder for each system and the
    // build takes this computer's.
    #if os(Linux)
    let hostSystem = "linux"
    #elseif os(Windows)
    let hostSystem = "windows"
    #else
    let hostSystem = "apple"
    #endif
    shared.dependencies += ["CoreHostApi", "CoreHostImpl", "CoreOutsidePlayerApi", "CoreOutsidePlayerImpl"]
    package.targets += [
        .target(name: "CoreHostApi", path: "source/core/host/api"),
        .target(name: "CoreHostImpl", dependencies: ["CoreHostApi", di], path: "source/core/host/impl",
                exclude: ["apple", "linux", "windows"].filter { $0 != hostSystem },
                plugins: [.plugin(name: "SafeDIGenerator", package: "SafeDI")]),
        // A player in a window of its own (mpv): starting it and the channel to it, again one folder for each system.
        .target(name: "CoreOutsidePlayerApi", path: "source/core/outsideplayer/api"),
        .target(name: "CoreOutsidePlayerImpl", dependencies: ["CoreOutsidePlayerApi", di], path: "source/core/outsideplayer/impl",
                exclude: ["apple", "linux", "windows"].filter { $0 != hostSystem },
                plugins: [.plugin(name: "SafeDIGenerator", package: "SafeDI")]),
        .executableTarget(name: "hourglass", dependencies: ["SharedApp"], path: "platform/terminal"),
        .testTarget(name: "TerminalTests", dependencies: shared.dependencies.filter { if case .byNameItem(let name, _) = $0 { !name.hasSuffix("Plugin") } else { true } } + ["SharedApp"],
                    path: "tests/terminal"),
    ]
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
