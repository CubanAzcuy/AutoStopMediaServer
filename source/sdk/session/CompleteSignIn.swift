import CoreStorageApi
import SafeDI
import SdkApi

/// The end of every sign-in: what has to be saved, then the session. Once started it finishes, even
/// if the screen is left half way (the calling task is cancelled), so nobody is saved without being
/// signed in.
@Instantiable
public struct CompleteSignIn: Instantiable, Sendable {
    @Received let serverStore: any ServerStore
    @Received let signInManager: any SignInManager

    public init(serverStore: any ServerStore, signInManager: any SignInManager) {
        self.serverStore = serverStore
        self.signInManager = signInManager
    }

    /// A saved `user` picked again: their saved token, now the last one used.
    public func savedUser(server: SavedServer, user: SavedUser) async throws {
        try await Task {
            try await serverStore.touchUser(baseUrl: server.baseUrl, userId: user.userId)
            await signInManager.signIn(.owner(PrimaryAccountOwner(server: server, user: user)))
        }
        .value
    }

    /// A new sign-in on `server`: remembers the server and, when it says who signed in, the user.
    public func newSignIn(kind: ServerKind, server: ServerInfo, session: Session) async throws {
        try await Task {
            try await serverStore.saveServer(
                baseUrl: server.baseUrl,
                kind: kind,
                name: server.name,
            )
            if let user = session.user {
                try await serverStore.saveUser(
                    baseUrl: server.baseUrl,
                    userId: user.id,
                    userName: user.name,
                    imageUrl: user.imageUrl,
                    accessToken: session.accessToken,
                )
            }
            await signInManager.signIn(
                .owner(PrimaryAccountOwner(kind: kind, serverName: server.name, session: session))
            )
        }
        .value
    }
}
