import CoreBasics
import SdkApi
import SwiftMultiplatformHttp

/// The server's REST calls this app makes, one function each, as one client on one server (signed
/// in when the headers carry a token). The same calls, with the same parameters, as the Jellyfin
/// Kotlin SDK made. A status outside 2xx is thrown as an `ApiError`.
struct Operations: Sendable {
    /// How long a whole call may take (the SDK's request time-out).
    private static let callTimeout = 30.0

    let http: any HttpClient
    let baseUrl: String
    let headers: [String: String]

    // MARK: - Server and sign-in

    func getPublicSystemInfo() async throws -> PublicSystemInfo {
        try await get(url(["System", "Info", "Public"]))
    }

    func authenticateUserByName(username: String, password: String) async throws
        -> AuthenticationResult
    {
        try await post(
            url(["Users", "AuthenticateByName"]),
            body: AuthenticateUserByName(username: username, password: password),
        )
    }

    func initiateQuickConnect() async throws -> QuickConnectResult {
        try decode(await send(url(["QuickConnect", "Initiate"]), method: "POST"))
    }

    func getQuickConnectState(secret: String) async throws -> QuickConnectResult {
        try await get(url(["QuickConnect", "Connect"], [("secret", secret)]))
    }

    func authenticateWithQuickConnect(secret: String) async throws -> AuthenticationResult {
        try await post(
            url(["Users", "AuthenticateWithQuickConnect"]),
            body: QuickConnectDto(secret: secret),
        )
    }

    // MARK: - Browsing

    func getUserViews(userId: String?) async throws -> BaseItemQueryResult {
        try await get(url(["UserViews"], [("userId", userId)]))
    }

    func getItems(_ query: ItemsQuery) async throws -> BaseItemQueryResult {
        try await get(url(["Items"], query.parameters))
    }

    func getItem(itemId: String, userId: String?) async throws -> BaseItemDto {
        try await get(url(["Items", itemId], [("userId", userId)]))
    }

    func getSimilarItems(itemId: String, userId: String?, limit: Int, fields: [String]) async throws
        -> BaseItemQueryResult
    {
        try await get(
            url(
                ["Items", itemId, "Similar"],
                [("userId", userId), ("limit", String(limit))] + fields.map { ("fields", $0) },
            )
        )
    }

    func getEpisodes(seriesId: String, query: ItemsQuery) async throws -> BaseItemQueryResult {
        try await get(url(["Shows", seriesId, "Episodes"], query.parameters))
    }

    func getResumeItems(_ query: ItemsQuery) async throws -> BaseItemQueryResult {
        try await get(url(["UserItems", "Resume"], query.parameters))
    }

    func getLatestMedia(_ query: ItemsQuery) async throws -> [BaseItemDto] {
        try await get(url(["Items", "Latest"], query.parameters))
    }

    func getLocalTrailers(itemId: String, userId: String?) async throws -> [BaseItemDto] {
        try await get(url(["Items", itemId, "LocalTrailers"], [("userId", userId)]))
    }

    func getSpecialFeatures(itemId: String, userId: String?) async throws -> [BaseItemDto] {
        try await get(url(["Items", itemId, "SpecialFeatures"], [("userId", userId)]))
    }

    // MARK: - Marks

    func markPlayedItem(itemId: String, userId: String?, played: Bool) async throws {
        _ = try await send(
            url(["UserPlayedItems", itemId], [("userId", userId)]),
            method: played ? "POST" : "DELETE",
        )
    }

    func markFavoriteItem(itemId: String, userId: String?, favorite: Bool) async throws {
        _ = try await send(
            url(["UserFavoriteItems", itemId], [("userId", userId)]),
            method: favorite ? "POST" : "DELETE",
        )
    }

    // MARK: - Playback

    func getPostedPlaybackInfo(itemId: String, data: PlaybackInfoDto) async throws
        -> PlaybackInfoResponse
    {
        try await post(url(["Items", itemId, "PlaybackInfo"]), body: data)
    }

    /// Whether the server sees this device on its own network.
    func getEndpointInfo() async throws -> EndpointInfo {
        try await get(url(["System", "Endpoint"]))
    }

    func reportPlaybackStart(_ info: PlaybackStateInfo) async throws {
        _ = try await send(url(["Sessions", "Playing"]), method: "POST", body: encode(info))
    }

    func reportPlaybackProgress(_ info: PlaybackStateInfo) async throws {
        _ = try await send(
            url(["Sessions", "Playing", "Progress"]),
            method: "POST",
            body: encode(info),
        )
    }

    func reportPlaybackStopped(_ info: PlaybackStopInfo) async throws {
        _ = try await send(
            url(["Sessions", "Playing", "Stopped"]),
            method: "POST",
            body: encode(info),
        )
    }

    func stopEncoding(deviceId: String, playSessionId: String) async throws {
        _ = try await send(
            url(
                ["Videos", "ActiveEncodings"],
                [("deviceId", deviceId), ("playSessionId", playSessionId)],
            ),
            method: "DELETE",
            within: 1,
        )
    }

    /// The address of the file as it is (for the player, which sends the headers itself).
    func videoStreamUrl(
        itemId: String,
        mediaSourceId: String?,
        playSessionId: String?,
        tag: String?,
    ) -> String {
        url(
            ["Videos", itemId, "stream"],
            [
                ("static", "true"), ("mediaSourceId", mediaSourceId),
                ("playSessionId", playSessionId), ("tag", tag),
            ],
        )
        .description
    }

    // MARK: - Sending

    private func url(_ segments: [String], _ query: [(String, String?)] = []) -> HttpUrl {
        let path = segments.reduce(HttpUrl(baseUrl)) { address, segment in
            address.addPathSegment(segment)
        }
        return query.reduce(path) { address, parameter in
            address.addQueryParameter(parameter.0, parameter.1)
        }
    }

    private func get<Answer: Decodable>(_ url: HttpUrl) async throws -> Answer {
        try decode(await send(url))
    }

    private func post<Answer: Decodable>(_ url: HttpUrl, body: some Encodable) async throws
        -> Answer
    {
        try decode(await send(url, method: "POST", body: encode(body)))
    }

    private func encode(_ value: some Encodable) throws -> [UInt8] {
        Array(try JSONEncoder().encode(value))
    }

    private func decode<Answer: Decodable>(_ bytes: [UInt8]) throws -> Answer {
        try JSONDecoder().decode(Answer.self, from: Data(bytes))
    }

    private func send(
        _ url: HttpUrl,
        method: String = "GET",
        body: [UInt8]? = nil,
        within: Double? = nil,
    ) async throws -> [UInt8] {
        var request = HttpRequest(url, method: method, body: body)
        for (name, value) in headers { request.headers[name] = value }
        request.headers["Accept"] = "application/json"
        if body != nil { request.headers["Content-Type"] = "application/json" }
        request.callTimeout = within ?? Operations.callTimeout
        let response = try await http.send(request)
        guard response.isSuccessful else { throw ApiError.fromStatus(response.status) }
        return response.body
    }
}

/// The query of a list of items. Nil and empty are left out; a list is the same name repeated, as
/// the SDK wrote it.
struct ItemsQuery: Sendable {
    var userId: String?
    var maxOfficialRating: String?
    var parentId: String?
    var searchTerm: String?
    var adjacentTo: String?
    var startIndex: Int?
    var limit: Int?
    var recursive: Bool?
    var isFavorite: Bool?
    var enableUserData: Bool?
    var includeItemTypes: [String] = []
    var sortBy: [String] = []
    var sortOrder: [String] = []
    var fields: [String] = []
    var enableImageTypes: [String] = []

    var parameters: [(String, String?)] {
        let single: [(String, String?)] = [
            ("userId", userId), ("maxOfficialRating", maxOfficialRating), ("parentId", parentId),
            ("searchTerm", searchTerm),
            ("adjacentTo", adjacentTo), ("startIndex", startIndex.map { String($0) }),
            ("limit", limit.map { String($0) }),
            ("recursive", recursive.map { String($0) }),
            ("isFavorite", isFavorite.map { String($0) }),
            ("enableUserData", enableUserData.map { String($0) }),
        ]
        return single + includeItemTypes.map { ("includeItemTypes", $0) }
            + sortBy.map { ("sortBy", $0) } + sortOrder.map { ("sortOrder", $0) }
            + fields.map { ("fields", $0) } + enableImageTypes.map { ("enableImageTypes", $0) }
    }
}
