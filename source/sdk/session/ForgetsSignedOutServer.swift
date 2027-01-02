import CoreStorageApi
import SdkApi

/// Signing out forgets the server too: its users, their tokens and everything saved for it. A web
/// page's storage can be read by any script on its origin and by whoever uses the browser next, so
/// nothing is left there.
public struct ForgetsSignedOutServer: SignOutCleanup {
    private let serverStore: any ServerStore
    /// Run when that left no server: whatever else the app keeps goes.
    private let forgetEverything: @Sendable () async -> Void

    /// Run whenever a server has gone: what was kept of it outside the stores goes too.
    private let removed: @Sendable () async -> Void

    public init(
        serverStore: any ServerStore,
        removed: @escaping @Sendable () async -> Void = {},
        forgetEverything: @escaping @Sendable () async -> Void,
    ) {
        self.serverStore = serverStore
        self.removed = removed
        self.forgetEverything = forgetEverything
    }

    public func ownerSignedOut(baseUrl: String) async {
        try? await serverStore.removeServer(baseUrl: baseUrl)
        await removed()
        if (try? await serverStore.hasServers()) == false { await forgetEverything() }
    }
}
