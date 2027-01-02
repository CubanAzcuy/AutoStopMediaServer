import CoreStorageApi
import FeatureStartApi
import SafeDI
import SdkSession

/// The checks run while the start screen animates (saved servers, a still-valid session, ...).
/// It returns where the app should go next. `StartPresenter` waits for it and for the animation.
public protocol StartupCheck: Sendable {
    func destination() async throws -> StartDestination
}

/// Where to go from what's saved:
/// 1. a saved user (the last one used): start their session and go to Home, as them
/// 2. saved servers but no user: the accounts list
/// 3. nothing saved: add a server
///
/// It doesn't ask the server first, so the app opens straight away even offline. If the saved token
/// was revoked, the first call gets a 401, which ends the session and shows the accounts
/// (`SignInManager.rejected`). A storage failure falls back to adding a server rather than getting
/// stuck.
@Instantiable(fulfillingAdditionalTypes: [StartupCheck.self])
public struct SavedSessionCheck: StartupCheck, Instantiable {
    @Received private let serverStore: any ServerStore
    @Received private let signInManager: any SignInManager

    public init(serverStore: any ServerStore, signInManager: any SignInManager) {
        self.serverStore = serverStore
        self.signInManager = signInManager
    }

    public func destination() async -> StartDestination {
        if await signInManager.resumeLastSession() { return .home }
        let hasServers = (try? await serverStore.hasServers()) ?? false
        return hasServers ? .accounts : .addServer
    }
}
