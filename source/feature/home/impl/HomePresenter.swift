import CoreNavigation
import CorePresenter
import FeatureAccountsApi
import SafeDI
import SdkSession
import SwiftMultiplatformRuntime

/// The libraries that were read, and for which session and which try.
private struct Read: Equatable {
    var load: Load
    var libraries: HomeLibraries
}

/// One reading of the libraries: of whose session, and the how-many-th try.
private struct Load: Hashable {
    var account: String
    var session: ObjectIdentifier
    var attempt: Int
}

/// Shows who is signed in and the server's libraries. When the session ends (signed out, or the server rejected it) it goes to Accounts.
@Instantiable
public struct HomePresenter: Presenter, Instantiable {
    @Received private let signInManager: any SignInManager

    public init(signInManager: any SignInManager) {
        self.signInManager = signInManager
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<HomeState, HomeEvent> {
        let graph = remember { mutableStateOf(signInManager.signedIn) }
        let read = rememberRetained { mutableStateOf(Read?.none) }
        let attempt = rememberRetained { mutableStateOf(0) }
        let signingOut = rememberRetained { mutableStateOf(false) }

        StartedEffect(0) {
            // A screen restored after the app was stopped comes back without a session.
            if signInManager.signedIn == nil { _ = await signInManager.resumeLastSession() }
            for await now in signInManager.observeSignedIn() {
                guard !Task.isCancelled else { return }
                graph.value = now
                if now == nil {
                    signingOut.value = false
                    navigator.goTo(Accounts())
                }
            }
        }

        let session = graph.value
        let load = session.map { Load(account: "\($0.active.baseUrl) \($0.active.accountId)", session: ObjectIdentifier($0), attempt: attempt.value) }
        if let session, let load {
            StartedOnceEffect(load) {
                let result = await session.library.libraries()
                guard !Task.isCancelled else { return }
                let libraries: HomeLibraries = switch result {
                case .content(let found): .loaded(found)
                case .error(let error): .failed(error.message)
                }
                read.value = Read(load: load, libraries: libraries)
            }
        }

        // Ends the session; the effect above then goes to Accounts.
        if signingOut.value {
            StartedEffect(1) { await signInManager.signOut() }
        }

        let eventSink = rememberEventSink { (event: HomeEvent) in
            switch event {
            case .retryClicked: attempt.value += 1
            case .switchAccountClicked: navigator.push(Accounts())
            case .signOutClicked: signingOut.value = true
            }
        }

        let account = session.map { HomeAccount(id: $0.active.accountId, name: $0.active.displayName, serverName: $0.active.serverName, kind: $0.active.kind) }
        let libraries = read.value.flatMap { $0.load == load ? $0.libraries : nil } ?? .loading
        return Screen(HomeState(account: account, libraries: libraries, signingOut: signingOut.value), eventSink)
    }
}
