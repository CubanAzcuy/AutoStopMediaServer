import SwiftMultiplatformHttp

/// plex.tv endpoints (sign-in, the account). Server endpoints use the base URL passed to createApi.
public let PLEX_TV_BASE = "https://plex.tv"

/// Identifies this app to Plex, like Jellyfin's ClientInfo / DeviceInfo.
public struct PlexClientInfo: Equatable, Sendable {
    public var product: String
    public var version: String
    public var clientId: String
    public var platform: String
    public var device: String

    public init(
        product: String,
        version: String,
        clientId: String,
        platform: String,
        device: String,
    ) {
        self.product = product
        self.version = version
        self.clientId = clientId
        self.platform = platform
        self.device = device
    }

    public static let standard = PlexClientInfo(
        product: "Hour Glass TV",
        version: "1.0",
        // The app's old name, for good: Plex ties the sign-ins to it.
        clientId: "looking-glass-tv-android",
        platform: "Android TV",
        device: "Android TV",
    )
}

/// Entry point, mirroring Jellyfin's createJellyfin { }.
public func createPlex(httpClient: any HttpClient, clientInfo: PlexClientInfo = .standard) -> Plex {
    Plex(clientInfo: clientInfo, http: httpClient)
}

public struct Plex: Sendable {
    public let clientInfo: PlexClientInfo
    let http: any HttpClient

    /// Mirrors Jellyfin.createApi(baseUrl, accessToken). baseUrl is the Plex Media Server; nil for plex.tv-only calls.
    /// `timeout`: seconds one call may take, start to end.
    public func createApi(baseUrl: String? = nil, accessToken: String? = nil, timeout: Double = 15)
        -> PlexApiClient
    {
        PlexApiClient(
            plex: self,
            baseUrl: baseUrl.map(withoutTrailingSlashes),
            accessToken: accessToken,
            timeout: timeout,
        )
    }

    private func withoutTrailingSlashes(_ address: String) -> String {
        var trimmed = address
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        return trimmed
    }
}

/// Typed API surface, grouped the same way as the Jellyfin SDK's ApiClient.
public struct PlexApiClient: Sendable {
    let plex: Plex
    public let baseUrl: String?
    public let accessToken: String?
    let timeout: Double

    var systemApi: PlexSystemOperations { PlexSystemOperations(api: self) }
    var authenticationApi: PlexAuthenticationOperations { PlexAuthenticationOperations(api: self) }
    var userApi: PlexUserOperations { PlexUserOperations(api: self) }
    var libraryApi: PlexLibraryOperations { PlexLibraryOperations(api: self) }
    var searchApi: PlexSearchOperations { PlexSearchOperations(api: self) }
    var resourcesApi: PlexResourcesOperations { PlexResourcesOperations(api: self) }

    func requireBaseUrl() throws -> String {
        guard let baseUrl else {
            throw PlexException(message: "This call needs a Plex Media Server base URL")
        }
        return baseUrl
    }

    /// The headers every request to Plex carries: who's asking (this app, this device) and, signed
    /// in, the token. For requests made outside this client, e.g. the video player's: the server
    /// then sees playback as this device, the same as our API calls.
    public func requestHeaders() -> [String: String] {
        let info = plex.clientInfo
        var headers = [
            "X-Plex-Client-Identifier": info.clientId,
            "X-Plex-Product": info.product,
            "X-Plex-Version": info.version,
            "X-Plex-Platform": info.platform,
            "X-Plex-Device": info.device,
        ]
        if let accessToken { headers["X-Plex-Token"] = accessToken }
        return headers
    }

    /// The file at `partKey` (a Part's key, "/library/parts/…/file.mkv") as it is: direct play.
    func partUrl(_ partKey: String) throws -> String {
        let base = try requireBaseUrl()
        return partKey.hasPrefix("/") ? base + partKey : "\(base)/\(partKey)"
    }

    /// The server's HLS stream of `ratingKey`'s `mediaIndex`th version: Plex copies the video and
    /// audio when this device can play them and re-encodes what it can't. `audioStreamId` /
    /// `subtitleStreamId`: the tracks to keep (Stream ids; nil: the default audio, no subtitles).
    /// `session`: a new id per playback, to stop or report on it later.
    func transcodeUrl(
        ratingKey: String,
        mediaIndex: Int,
        audioStreamId: String?,
        subtitleStreamId: String?,
        session: String,
    ) throws -> String {
        HttpUrl("\(try requireBaseUrl())/video/:/transcode/universal/start.m3u8")
            .addQueryParameter("path", "/library/metadata/\(ratingKey)")
            .addQueryParameter("mediaIndex", String(mediaIndex))
            .addQueryParameter("partIndex", "0")
            .addQueryParameter("protocol", "hls")
            .addQueryParameter("fastSeek", "1")
            .addQueryParameter("copyts", "1")
            .addQueryParameter("directPlay", "0")
            .addQueryParameter("directStream", "1")
            .addQueryParameter("directStreamAudio", "1")
            .addQueryParameter("session", session)
            .addQueryParameter("audioStreamID", audioStreamId)
            .addQueryParameter("subtitleStreamID", subtitleStreamId)
            .addQueryParameter("subtitles", subtitleStreamId == nil ? "none" : "auto")
            .description
    }

    /// A request to `url` with our headers, asking for JSON.
    func request(_ url: HttpUrl, method: String) -> HttpRequest {
        var headers = HttpHeaders(requestHeaders().map { ($0.key, $0.value) })
        headers["Accept"] = "application/json"
        var request = HttpRequest(url, method: method, headers: headers)
        request.callTimeout = timeout
        request.connectTimeout = min(request.connectTimeout, timeout)
        request.readTimeout = timeout
        return request
    }
}

/// Same shape as Jellyfin's Response<T>: the parsed body plus the HTTP status.
struct PlexResponse<Content: Sendable>: Sendable {
    let content: Content
    let status: Int

    func map<Mapped: Sendable>(_ transform: (Content) -> Mapped) -> PlexResponse<Mapped> {
        PlexResponse<Mapped>(content: transform(content), status: status)
    }
}

/// `status` is the HTTP status when Plex answered with a non-2xx code, else nil.
struct PlexException: Error, Equatable {
    var message: String
    var status: Int? = nil
}
