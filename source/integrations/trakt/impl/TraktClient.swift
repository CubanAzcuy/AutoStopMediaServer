import CoreBasics
import DataLibraryApi
import SafeDI
import SwiftMultiplatformHttp

/// Trakt client: device-code sign-in (the TV shows a code, the user approves it on their phone),
/// scrobbling, and watch history.
@Instantiable(fulfillingAdditionalTypes: [TraktApi.self])
public struct TraktClient: TraktApi, Instantiable {
    private static let base = "https://api.trakt.tv"

    /// Said when a list comes in pages.
    private static let pageCountHeader = "X-Pagination-Page-Count"

    private static let userAgent = "HourGlass/1.0"

    /// Seconds one call may take, start to end.
    private static let callTimeout = 30.0

    @Received private let traktKeys: TraktKeys
    @Received private let http: any HttpClient

    public init(traktKeys: TraktKeys, http: any HttpClient) {
        self.traktKeys = traktKeys
        self.http = http
    }

    public var configured: Bool { !traktKeys.clientId.allSatisfy(\.isWhitespace) }

    /// Sent only when the app has one.
    private var secret: String? {
        traktKeys.clientSecret.allSatisfy(\.isWhitespace) ? nil : traktKeys.clientSecret
    }

    public func startDeviceAuth() async throws -> TraktDeviceCode {
        try await call {
            let body = DeviceCodeRequest(clientId: traktKeys.clientId)
            let response: DeviceCodeResponse = try decoded(
                try checked(try await post("/oauth/device/code", body: body))
            )
            return TraktDeviceCode(
                deviceCode: response.deviceCode,
                userCode: response.userCode,
                verificationUrl: response.verificationUrl,
                intervalSeconds: response.interval,
                expiresInSeconds: response.expiresIn,
            )
        }
    }

    /// Step 2: poll every `TraktDeviceCode.intervalSeconds`. Returns nil while the user has not
    /// approved yet. Throws `TraktException` if the code was denied or expired.
    public func pollDeviceAuth(code: TraktDeviceCode) async throws -> TraktTokens? {
        try await call {
            let body = DeviceTokenRequest(
                code: code.deviceCode,
                clientId: traktKeys.clientId,
                clientSecret: secret,
            )
            let response = try await post("/oauth/device/token", body: body)
            switch devicePollOf(response.status) {
                case .approved: return toTokens(try decoded(response))
                case .pending: return nil
                case .slowDown: throw TraktException.slowDown
                case .failed(let message): throw TraktException.failed(message)
            }
        }
    }

    public func refresh(refreshToken: String) async throws -> TraktTokens {
        try await call {
            let body = RefreshRequest(
                refreshToken: refreshToken,
                clientId: traktKeys.clientId,
                clientSecret: secret,
            )
            let response = try await post("/oauth/token", body: body)
            if !response.isSuccessful
                && isRevokedGrant(status: response.status, body: response.text)
            {
                throw TraktException.revoked
            }
            return toTokens(try decoded(try checked(response)))
        }
    }

    public func username(accessToken: String) async throws -> String {
        try await call {
            let response: SettingsResponse = try decoded(
                try checked(
                    try await get(HttpUrl(Self.base + "/users/settings"), accessToken: accessToken)
                )
            )
            return response.user.username
        }
    }

    public func scrobble(
        accessToken: String,
        action: ScrobbleAction,
        media: TraktMedia,
        progressPercent: Double,
    ) async throws {
        try await call {
            let body = toScrobbleBody(media, progress: progressPercent)
            _ = try checked(
                try await post(
                    "/scrobble/\(action.rawValue)",
                    body: body,
                    accessToken: accessToken,
                )
            )
        }
    }

    public func addToHistory(accessToken: String, media: [TraktMedia]) async throws {
        try await call {
            _ = try checked(
                try await post(
                    "/sync/history",
                    body: toHistoryBody(media),
                    accessToken: accessToken,
                )
            )
        }
    }

    public func removeFromHistory(accessToken: String, media: [TraktMedia]) async throws {
        try await call {
            _ = try checked(
                try await post(
                    "/sync/history/remove",
                    body: toHistoryBody(media),
                    accessToken: accessToken,
                )
            )
        }
    }

    public func watched(accessToken: String) async throws -> TraktWatched {
        try await call {
            let movies: [WatchedMovieJson] = try await allPages(
                "/sync/watched/movies",
                accessToken: accessToken,
            )
            let shows: [WatchedShowJson] = try await allPages(
                "/sync/watched/shows",
                accessToken: accessToken,
            )
            return TraktWatched(
                movies: movies.map { toIds($0.movie.ids) },
                episodes: shows.flatMap { watched in
                    let show = toIds(watched.show.ids)
                    return (watched.seasons ?? [])
                        .flatMap { season in
                            season.episodes.map {
                                TraktMedia.episode(
                                    show: show,
                                    season: season.number,
                                    number: $0.number,
                                )
                            }
                        }
                },
            )
        }
    }

    // MARK: - Helpers

    /// The whole list at `path`: the first answer, and the other pages when it says there are more.
    private func allPages<Item: Decodable>(_ path: String, accessToken: String) async throws
        -> [Item]
    {
        let url = HttpUrl(Self.base + path)
        let first = try checked(try await get(url, accessToken: accessToken))
        var items: [Item] = try decoded(first)
        let pages = pageCountOf(first.headers[Self.pageCountHeader])
        if pages < 2 { return items }
        for page in 2...pages {
            let response = try checked(
                try await get(
                    url.addQueryParameter("page", String(page)),
                    accessToken: accessToken,
                )
            )
            let more: [Item] = try decoded(response)
            items += more
        }
        return items
    }

    private func get(_ url: HttpUrl, accessToken: String) async throws -> HttpResponse {
        try await http.send(request(url, method: "GET", accessToken: accessToken))
    }

    private func post<Body: Encodable>(_ path: String, body: Body, accessToken: String? = nil)
        async throws -> HttpResponse
    {
        var asked = request(HttpUrl(Self.base + path), method: "POST", accessToken: accessToken)
        asked.body = Array(try JSONEncoder().encode(body))
        // A body can hold the secret or a token: it goes to Trakt and nowhere it points to.
        asked.followRedirects = false
        return try await http.send(asked)
    }

    private func request(_ url: HttpUrl, method: String, accessToken: String?) -> HttpRequest {
        var asked = HttpRequest(
            url,
            method: method,
            headers: [
                "Content-Type": "application/json",
                "Accept": "application/json",
                "User-Agent": Self.userAgent,
                "trakt-api-version": "2",
                "trakt-api-key": traktKeys.clientId,
            ],
        )
        if let accessToken { asked.headers["Authorization"] = "Bearer \(accessToken)" }
        asked.privateHeaders = ["trakt-api-key"]
        asked.callTimeout = Self.callTimeout
        return asked
    }

    private func checked(_ response: HttpResponse) throws -> HttpResponse {
        if !response.isSuccessful {
            throw TraktException.failed("Trakt returned \(response.status)")
        }
        return response
    }

    private func decoded<Content: Decodable>(_ response: HttpResponse) throws -> Content {
        try JSONDecoder().decode(Content.self, from: Data(response.body))
    }

    private func toTokens(_ response: TokenResponse) -> TraktTokens {
        TraktTokens(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken,
            expiresInSeconds: response.expiresIn,
        )
    }

    private func toJson(_ ids: TraktIds) -> IdsJson {
        IdsJson(tmdb: ids.tmdb, imdb: ids.imdb, tvdb: ids.tvdb)
    }

    private func toIds(_ json: IdsJson) -> TraktIds {
        TraktIds(tmdb: json.tmdb, imdb: json.imdb, tvdb: json.tvdb)
    }

    private func toScrobbleBody(_ media: TraktMedia, progress: Double) -> ScrobbleBody {
        switch media {
            case .movie(let ids):
                ScrobbleBody(movie: RefJson(ids: toJson(ids)), progress: progress)
            case .episode(let show, let season, let number):
                ScrobbleBody(
                    show: RefJson(ids: toJson(show)),
                    episode: EpisodeNumberJson(season: season, number: number),
                    progress: progress,
                )
        }
    }

    /// Movies as they come; episodes by show, then season.
    private func toHistoryBody(_ media: [TraktMedia]) -> HistoryBody {
        var movies: [RefJson] = []
        var shows: [TraktIds] = []
        var seasons: [TraktIds: [Int]] = [:]
        var episodes: [TraktIds: [Int: [Int]]] = [:]
        for item in media {
            switch item {
                case .movie(let ids):
                    movies.append(RefJson(ids: toJson(ids)))
                case .episode(let show, let season, let number):
                    if seasons[show] == nil { shows.append(show) }
                    if episodes[show]?[season] == nil { seasons[show, default: []].append(season) }
                    episodes[show, default: [:]][season, default: []].append(number)
            }
        }
        let showRefs = shows.map { show in
            ShowRefJson(
                ids: toJson(show),
                seasons: (seasons[show] ?? [])
                    .map { season in
                        SeasonRefJson(
                            number: season,
                            episodes: (episodes[show]?[season] ?? [])
                                .map { EpisodeRefJson(number: $0) },
                        )
                    },
            )
        }
        return HistoryBody(movies: movies, shows: showRefs)
    }

    /// Any failure as a `TraktException` (a cancelled task stays cancelled). The words name no
    /// address and hold no token.
    private func call<Value>(_ block: () async throws -> Value) async throws -> Value {
        do {
            return try await block()
        } catch let error as CancellationError {
            throw error
        } catch let error as TraktException {
            throw error
        } catch let error as HttpError {
            try Task.checkCancellation()
            throw TraktException.failed("Trakt request failed: \(wordsFor(error))")
        } catch is DecodingError {
            throw TraktException.failed("Trakt request failed: unexpected answer")
        } catch {
            try Task.checkCancellation()
            throw TraktException.failed("Trakt request failed")
        }
    }

    private func wordsFor(_ error: HttpError) -> String {
        switch error {
            case .timeout: "timed out"
            case .network: "no connection"
            case .truncated: "the connection closed early"
            case .invalidRequest: "not a usable request"
            case .tooManyRedirects: "too many redirects"
        }
    }
}
