import SafeDI
import SdkApi
import SdkJellyfin
import SdkPlex
import SwiftMultiplatformHttp

/// The APIs for a kind of server (Jellyfin or Plex), split by purpose:
/// - `server`: reaching a server and signing in. No session. Jellyfin's also adopts
///   `PasswordSignIn`.
/// - `library`: bound to a session, read from the `SessionProvider` on every call. A 401 from any
///   of its calls runs `onUnauthorized` (the session ends there).
///
/// Screens before sign-in use `server`; signed-in screens use the session's `SessionGraph.library`.
/// A protocol so tests can hand back fakes.
public protocol MediaApis: Sendable {
    func server(kind: ServerKind) -> any ServerApi

    /// `ceiling`: ask the server only for titles rated up to it (a sub account's age limit); nil:
    /// everything.
    func library(
        kind: ServerKind,
        session: @escaping SessionProvider,
        onUnauthorized: @escaping @Sendable () async -> Void,
        ceiling: RatingCeiling?,
    ) -> any LibraryApi
}

extension JellyfinServerApi: PasswordSignIn {}

@Instantiable(fulfillingAdditionalTypes: [MediaApis.self])
public final class DefaultMediaApis: MediaApis, Instantiable {
    /// The app's one HTTP client: both kinds of server go through it.
    @Received let http: any HttpClient
    /// This device's own id and name, so two devices don't sign each other out.
    @Received let deviceIdentity: DeviceIdentity
    @Received let appIdentity: AppIdentity
    @Received let devicePlayback: DevicePlayback

    public init(
        http: any HttpClient,
        deviceIdentity: DeviceIdentity,
        appIdentity: AppIdentity,
        devicePlayback: DevicePlayback = DevicePlayback(),
    ) {
        self.http = http
        self.deviceIdentity = deviceIdentity
        self.appIdentity = appIdentity
        self.devicePlayback = devicePlayback
    }

    public func server(kind: ServerKind) -> any ServerApi {
        switch kind {
            case .jellyfin: JellyfinServerApi(client: jellyfin())
            case .plex: PlexServerApi(client: plex())
        }
    }

    public func library(
        kind: ServerKind,
        session: @escaping SessionProvider,
        onUnauthorized: @escaping @Sendable () async -> Void,
        ceiling: RatingCeiling?,
    ) -> any LibraryApi {
        switch kind {
            case .jellyfin:
                JellyfinLibraryApi(
                    client: jellyfin(),
                    sessionProvider: session,
                    onUnauthorized: onUnauthorized,
                    ceiling: ceiling,
                )
            case .plex:
                PlexLibraryApi(
                    client: plex(),
                    sessionProvider: session,
                    onUnauthorized: onUnauthorized,
                    ceiling: ceiling,
                    browserName: browserName,
                )
        }
    }

    @Sendable private func browserName() async -> String? {
        await devicePlayback.capabilities().browser?.name
    }

    // The clients hold no state of their own, so each API gets its own.
    private func jellyfin() -> JellyfinClient {
        JellyfinClient(
            http: http,
            clientName: appIdentity.name,
            clientVersion: appIdentity.version,
            deviceId: deviceIdentity.id,
            deviceName: deviceIdentity.name,
            capabilities: devicePlayback.capabilities,
        )
    }

    private func plex() -> PlexClient {
        let info = PlexClientInfo(
            product: appIdentity.name,
            version: appIdentity.version,
            clientId: deviceIdentity.id,
            platform: appIdentity.platform,
            device: deviceIdentity.name,
        )
        return PlexClient(plex: createPlex(httpClient: http, clientInfo: info))
    }
}
