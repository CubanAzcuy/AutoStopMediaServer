import SdkApi
/// Finding a Jellyfin server and signing in: with Quick Connect (matching the Plex PIN flow) or with a name and password. Stateless.
/// Local network discovery (UDP "who is JellyfinServer?" on port 7359) isn't done yet, because the HTTP library has no UDP: `discover` finds
/// nothing.
public struct JellyfinServerApi: ServerApi {
    private let client: JellyfinClient

    public init(client: JellyfinClient) {
        self.client = client
    }

    public var kind: ServerKind { .jellyfin }

    public func connect(address: String) async -> ApiResult<ServerInfo> {
        await client.call(address) {
            let url = normalizeServerAddress(address)
            let info = try await client.operations(baseUrl: url).getPublicSystemInfo()
            return ServerInfo(name: info.serverName ?? "Jellyfin", version: info.version, baseUrl: url)
        }
    }

    public func startSignIn(server: ServerInfo?) async -> ApiResult<SignInChallenge> {
        guard let base = server?.baseUrl else { return .error(.notConnected) }
        return await client.call(base) {
            let result = try await client.operations(baseUrl: base).initiateQuickConnect()
            guard let code = result.code, let secret = result.secret else { throw ApiError.invalidResponse(cause: "no Quick Connect code") }
            // The web app's Quick Connect page, where a signed-in user enters the code.
            return SignInChallenge(code: code, pollId: secret, url: "\(base)/web/#/quickconnect", serverUrl: base)
        }
    }

    /// An expired code is unknown to the server: `notFound`.
    public func checkSignIn(challenge: SignInChallenge) async -> ApiResult<Session?> {
        guard let base = challenge.serverUrl else { return .error(.notConnected) }
        return await client.call(base) {
            let operations = client.operations(baseUrl: base)
            let state = try await operations.getQuickConnectState(secret: challenge.pollId)
            guard state.authenticated == true else { return nil }
            let result = try await operations.authenticateWithQuickConnect(secret: challenge.pollId)
            return try session(result, baseUrl: base)
        }
    }

    /// Signs in to `server` with a user's name and password. A refusal is `signInRejected`.
    public func signIn(server: ServerInfo, name: String, password: String) async -> ApiResult<Session> {
        let base = server.baseUrl
        return await client.call(base) {
            do {
                let result = try await client.operations(baseUrl: base).authenticateUserByName(username: name, password: password)
                return try session(result, baseUrl: base)
            } catch ApiError.unauthorized {
                throw ApiError.signInRejected(user: name)
            }
        }
    }

    /// The sign-in result carries the whole user, so no extra call for the name.
    private func session(_ result: AuthenticationResult, baseUrl: String) throws -> Session {
        guard let token = result.accessToken else { throw ApiError.signInRejected() }
        return Session(baseUrl: baseUrl, accessToken: token, user: result.user.map { client.userProfile($0, baseUrl: baseUrl) })
    }
}
