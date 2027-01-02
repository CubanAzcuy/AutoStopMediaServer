// The web app's logic in a browser, without its screens: the real add-server and Home presenters,
// sign-in, stores and fetch, driven by ../run.ts, against stand-ins for the servers.
import CoreNavigation
import CorePictures
import CorePresenter
import CoreStorageApi
import CoreStorageImpl
import FeatureHomeImpl
import FeatureServerAddApi
import FeatureServerAddImpl
import JavaScriptEventLoop
import JavaScriptKit
import SdkApi
import SdkSession
import SharedApp
import SwiftMultiplatform
import SwiftMultiplatformMolecule
import SwiftMultiplatformRuntime
import SwiftMultiplatformWebBrowser
import TileUI

/// A presenter without a screen, as the logic tests run it.
@MainActor
final class Running<P: Presenter> {
    let navigator = RecordingNavigator()
    private var molecule: MoleculePresenter<Screen<P.State, P.Event>>!

    init(_ make: @escaping () -> P) {
        let owner = SimpleViewModelStoreOwner()
        let saved = SaveableStateRegistry()
        let lifecycle = Lifecycle(initial: .resumed)
        molecule = presentHeadless { [navigator] in
            var screen: Screen<P.State, P.Event>?
            CompositionLocalProvider(
                LocalSaveableStateRegistry.provides(saved),
                LocalViewModelStoreOwner.provides(owner),
                LocalLifecycle.provides(lifecycle),
            ) {
                screen = rememberPresenter(make).present(navigator: navigator)
            }
            return screen!
        }
    }

    var state: P.State { molecule.currentValue.state }
    func send(_ event: P.Event) { molecule.currentValue.eventSink(event) }
}

/// The app as one visit to the page has it.
@MainActor
final class Proof {
    private let component = AppComponent()
    private var serverAdd: Running<ServerAddPresenter>?
    private var home: Running<HomePresenter>?
    private var resumed = false
    let pictures = Pictures()

    func start() {
        Task { @MainActor in
            _ = await component.signIns.resumeLastSession()
            resumed = true
        }
    }

    func run(_ command: String, _ argument: String) {
        switch command {
            case "add":
                serverAdd = Running { [component] in component.serverAddScreen(ServerAdd()) }
            case "home": home = Running { [component] in component.homeScreen() }
            case "show", "made", "decode": picture(command, argument)
            case "signOut":
                Task { @MainActor [component] in
                    await component.signIns.signOut(notice: nil)
                    serverAdd = nil
                    home = nil
                }
            default: addServer(command, argument)
        }
    }

    /// What is done on the add-server screen.
    private func addServer(_ command: String, _ argument: String) {
        switch command {
            case "connect": serverAdd?.send(.connectClicked)
            case "enterAddress": serverAdd?.send(.enterAddressClicked)
            case "signIn": serverAdd?.send(.signInClicked)
            case "back": serverAdd?.send(.backPressed)
            case "connectTicked": serverAdd?.send(.connectSelectedClicked)
            default: fill(command, argument)
        }
    }

    /// What is chosen or typed there.
    private func fill(_ command: String, _ argument: String) {
        switch command {
            case "kind": serverAdd?.send(.typePicked(argument == "plex" ? .plex : .jellyfin))
            case "address": serverAdd?.send(.addressChanged(argument))
            case "name": serverAdd?.send(.nameChanged(argument))
            case "password": serverAdd?.send(.passwordChanged(argument))
            case "tick":
                if case .accountServers(_, let servers, _, _) = serverAdd?.state.panel,
                    let server = servers.first(where: { $0.name == argument })
                {
                    serverAdd?.send(.serverToggled(server))
                }
            default: fatalError("no command \(command)")
        }
    }

    private func picture(_ command: String, _ argument: String) {
        switch command {
            case "show": pictures.shown.value.append(argument)
            case "made":
                pictures.made.value = ImageBitmap(
                    pixels: [UInt32](repeating: 0xFF33_6699, count: 16 * 16),
                    width: 16,
                    height: 16,
                )
            default: decode(argument)
        }
    }

    private func decode(_ argument: String) {
        Task { @MainActor [pictures] in
            let request = ImageRequest(urlString: argument).resized(.fixed(64, 64))
            let bitmap = await SingletonImageLoader.get().execute(request).success?.image
                .toSwiftMultiplatformBitmap()
            pictures.decoded.value = bitmap
            pictures.result =
                bitmap.map { bitmap in
                    var pixels: [UInt32] = []
                    bitmap.readPixels(&pixels)
                    return
                        """
                        \(bitmap.width)x\(bitmap.height) \
                        \(pixels.first.map { String($0, radix: 16) } ?? "no pixels")
                        """
                } ?? "failed"
        }
    }

    /// What is there now, as JSON.
    func report() -> String {
        let report = JSObject.global.Object.function!.new()
        report.resumed = .boolean(resumed)
        report.signedIn = .boolean(component.signIns.signedIn != nil)
        report.panel = .string(serverAdd.map { String(describing: $0.state.panel) } ?? "")
        report.wentTo = .string(serverAdd.map { String(describing: $0.navigator.calls) } ?? "")
        report.home = .string(home.map { String(describing: $0.state.stage) } ?? "")
        let keys = JSObject.global.Object.function!.new()
        for (service, has) in component.hasServiceKeys { keys[service] = .boolean(has) }
        report.keys = .object(keys)
        report.decoded = .string(pictures.result)
        return JSObject.global.JSON.object!.stringify!(report).string!
    }
}

// It installs what runs Swift's tasks in a browser, and the page shows the pictures asked for.
let proof = MainActor.assumeIsolated { Proof() }
runWebApp { PicturePage(proof.pictures) }

Task { @MainActor in
    proof.start()
    let app = JSObject.global.Object.function!.new()
    app.report = .object(JSClosure { _ in .string(proof.report()) })
    app.run = .object(
        JSClosure { arguments in
            proof.run(arguments[0].string!, arguments.count > 1 ? arguments[1].string ?? "" : "")
            return .undefined
        }
    )
    JSObject.global.hourglass = .object(app)
}
