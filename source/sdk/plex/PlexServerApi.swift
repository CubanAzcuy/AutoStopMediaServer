import SdkApi

/// Reaching a Plex server and signing in. Account first: the PIN signs in the plex.tv account,
/// which then lists its servers (`accountServers`). Stateless.
public struct PlexServerApi: ServerApi {
    /// Where the user types the sign-in code.
    private static let linkUrl = "https://plex.tv/link"

    /// For a server that doesn't give its name.
    private static let unnamedServer = "Plex server"

    /// How many seconds one address gets to answer in connect(account:server:) before the next is
    /// tried.
    private static let reachTimeout = 4.0

    public let kind = ServerKind.plex

    /// Plex sign-in is for the account, which then lists its servers: no address needed.
    public let signInFlow = SignInFlow.accountFirst

    private let client: PlexClient

    public init(client: PlexClient) {
        self.client = client
    }

    public func connect(address: String) async -> ApiResult<ServerInfo> {
        await client.call(address) {
            let base = normalizeServerAddress(address)
            let system = client.plex.createApi(baseUrl: base).systemApi
            let identity = try await system.getIdentity().content
            // The name needs a token on most servers; before sign-in it's only there if the server
            // allows its local network without one.
            let name = try? await system.getServerRoot().content.friendlyName
            return ServerInfo(
                name: name ?? Self.unnamedServer,
                version: identity.version,
                baseUrl: base,
            )
        }
    }

    /// The PIN is for the account wherever it's started; `server` only says where the session
    /// points after.
    public func startSignIn(server: ServerInfo?) async -> ApiResult<SignInChallenge> {
        await client.call(server?.baseUrl) {
            let pin = try await client.plex.createApi().authenticationApi.createPin().content
            return SignInChallenge(
                code: pin.code,
                pollId: String(pin.id),
                url: Self.linkUrl,
                serverUrl: server?.baseUrl,
            )
        }
    }

    /// nil while the code is waiting to be typed in. An expired code is an error (`notFound`:
    /// plex.tv forgets it).
    public func checkSignIn(challenge: SignInChallenge) async -> ApiResult<Session?> {
        await client.call(challenge.serverUrl) { () async throws -> Session? in
            guard let pinId = Int64(challenge.pollId) else {
                throw ApiError.unknown(cause: "not a Plex code's id")
            }
            let pin = try await client.plex.createApi().authenticationApi.getPin(id: pinId).content
            guard let token = pin.authToken.nonBlank else { return nil }
            // The PIN only hands back a token; ask plex.tv whose it is.
            let account = try await client.plex.createApi(accessToken: token).userApi.getAccount()
                .content
            // Account first (no server yet): the session is for plex.tv until one is picked.
            return Session(
                baseUrl: challenge.serverUrl ?? PLEX_TV_BASE,
                accessToken: token,
                user: client.toUserProfile(account),
            )
        }
    }

    public func accountServers(account: Session) async -> ApiResult<[AccountServer]> {
        await client.call(PLEX_TV_BASE) {
            try await client.plex.createApi(accessToken: account.accessToken).resourcesApi
                .getResources().content
                .filter { $0.isServer && !$0.clientIdentifier.isBlank }
                .map { resource in
                    AccountServer(
                        id: resource.clientIdentifier,
                        name: resource.name.isBlank ? Self.unnamedServer : resource.name,
                        owned: resource.owned,
                        addresses: bestFirst(resource.connections ?? []),
                        // Shared servers have their own token; owned ones take the account's.
                        accessToken: resource.accessToken ?? account.accessToken,
                    )
                }
        }
    }

    public func connect(account: Session, server: AccountServer) async -> ApiResult<ServerSignIn> {
        await client.call(server.name) {
            for address in server.addresses {
                try Task.checkCancellation()
                guard let identity = await reach(address, token: server.accessToken) else {
                    continue
                }
                return ServerSignIn(
                    server: ServerInfo(
                        name: server.name,
                        version: identity.version,
                        baseUrl: address,
                    ),
                    session: Session(
                        baseUrl: address,
                        accessToken: server.accessToken,
                        user: account.user,
                    ),
                )
            }
            throw ApiError.unreachable(address: server.name)
        }
    }

    /// The server's identity at `address`, or nil if it doesn't answer within `reachTimeout`.
    private func reach(_ address: String, token: String) async -> IdentityContainer? {
        try? await client.plex
            .createApi(baseUrl: address, accessToken: token, timeout: Self.reachTimeout).systemApi
            .getIdentity().content
    }

    /// Addresses to try, best first: same network, then over the internet, then Plex's relay
    /// (slow). Same-network ones also get a plain http://ip:port fallback, for networks whose DNS
    /// blocks *.plex.direct names.
    private func bestFirst(_ connections: [PlexConnection]) -> [String] {
        let sameNetwork = connections.filter { $0.local && !$0.relay }
        let internet = connections.filter { !$0.local && !$0.relay }
        let relayed = connections.filter(\.relay)
        var addresses: [String] = []
        for connection in sameNetwork + internet + relayed {
            if !connection.uri.isBlank { addresses.append(connection.uri) }
            if connection.local && !connection.relay && !connection.address.isBlank {
                addresses.append("http://\(connection.address):\(connection.port)")
            }
        }
        var seen = Set<String>()
        return addresses.filter { seen.insert($0).inserted }
    }
}
