import SdkApi
import SwiftMultiplatformHttp

/// Our own small Jellyfin client, shared by the Jellyfin APIs (server, library): who this app and
/// box are, plus the error mapping and model conversion they all use. Make one per app.
public final class JellyfinClient: Sendable {
    let http: any HttpClient
    /// What this box plays; asked for each time (see `JellyfinCapabilities`).
    let capabilities: @Sendable () async -> JellyfinCapabilities
    private let authorization: AuthorizationHeader
    let speeds = DownloadSpeeds()
    let deviceId: String

    /// - `clientVersion`: the app's version as Jellyfin's dashboard shows it.
    /// - `deviceId`: this box's own id (one per install): Jellyfin keeps one sign-in per device id.
    /// - `deviceName`: this box as Jellyfin's dashboard shows it ("Google TV Streamer").
    public init(
        http: any HttpClient,
        clientName: String = "Hour Glass TV",
        clientVersion: String = "1.0",
        deviceId: String,
        deviceName: String = "Android TV",
        capabilities: @escaping @Sendable () async -> JellyfinCapabilities = { .basic },
    ) {
        self.http = http
        self.capabilities = capabilities
        self.deviceId = deviceId
        authorization = AuthorizationHeader(
            clientName: clientName,
            clientVersion: clientVersion,
            deviceId: deviceId,
            deviceName: deviceName,
        )
    }

    /// The headers every request to the server carries, the player's included: this app's identity,
    /// and the token when signed in.
    public func requestHeaders(accessToken: String?) -> [String: String] {
        ["Authorization": authorization.value(accessToken: accessToken)]
    }

    /// The server's calls at `baseUrl`, signed in when `accessToken` is set.
    func operations(baseUrl: String, accessToken: String? = nil) -> Operations {
        Operations(http: http, baseUrl: baseUrl, headers: requestHeaders(accessToken: accessToken))
    }

    /// The calls on `session`'s server, as its user.
    func operations(_ session: Session) -> Operations {
        operations(baseUrl: session.baseUrl, accessToken: session.accessToken)
    }

    /// Runs one call and turns any failure into an `ApiError`. `address` is named in "unreachable"
    /// errors.
    func call<Value: Sendable>(_ address: String?, _ block: () async throws -> Value) async
        -> ApiResult<Value>
    {
        do {
            return .content(try await block())
        } catch {
            return .error(JellyfinClient.apiError(error, address: address))
        }
    }

    /// `block` as `sessions`' current session, any failure as an `ApiError` (see `call`). The API
    /// classes each call it through their own `run`.
    func run<Value: Sendable>(
        _ sessions: SessionProvider,
        _ block: (Session) async throws -> Value,
    ) async -> ApiResult<Value> {
        let session = sessions()
        return await call(session.baseUrl) { try await block(session) }
    }

    static func apiError(_ error: any Error, address: String?) -> ApiError {
        if let httpError = error as? HttpError {
            return switch httpError {
                case .timeout: .timeout(cause: String(describing: httpError))
                case .network(let words): .fromNetworkMessage(words, address: address)
                case .truncated: .unreachable(address: address, cause: "the reply was cut off")
                case .tooManyRedirects: .invalidResponse(cause: "too many redirects")
                case .invalidRequest(let words): .unreachable(address: address, cause: words)
            }
        }
        return ApiError.fromNetwork(error) ?? .unknown(cause: String(describing: error))
    }

    /// Jellyfin user → `UserProfile`. The avatar URL needs no token (user images are public).
    func userProfile(_ user: UserDto, baseUrl: String) -> UserProfile {
        let id = jellyfinId(user.id) ?? ""
        return UserProfile(
            id: id,
            name: user.name ?? "",
            requiresPin: user.hasPassword ?? true,
            imageUrl: user.primaryImageTag.map { tag in
                HttpUrl(baseUrl).addPathSegment("UserImage").addQueryParameter("userId", id)
                    .addQueryParameter("tag", tag).description
            },
        )
    }
}

/// An id as the app keeps it: the server writes a UUID as 32 digits, the SDK showed it in the usual
/// 8-4-4-4-12.
func jellyfinId(_ id: String?) -> String? {
    guard let id else { return nil }
    guard id.count == 32, id.allSatisfy(\.isHexDigit) else { return id.lowercased() }
    let digits = Array(id.lowercased())
    let groups = [digits[0..<8], digits[8..<12], digits[12..<16], digits[16..<20], digits[20..<32]]
    return groups.map { String($0) }.joined(separator: "-")
}

extension BaseItemDto {
    /// Jellyfin item → `MediaItem`; nil for kinds we don't show (music, folders, collections…), so
    /// lists use `compactMap`. The metadata fields need `listFields` in the request; versions come
    /// only with media sources (the full item, from `details`).
    func toMediaItem(_ session: Session, libraryId: String?) -> MediaItem? {
        guard let itemType = itemType, let id = jellyfinId(id) else { return nil }
        let name = name ?? ""
        return MediaItem(
            id: id,
            name: name,
            year: productionYear,
            type: itemType,
            libraryId: libraryId,
            sortName: sortName.flatMap(nonBlank) ?? name,
            seasonNumber: itemType == .episode ? parentIndexNumber : nil,
            episodeNumber: itemType == .episode ? indexNumber : nil,
            seriesId: itemType == .episode ? jellyfinId(seriesId) : nil,
            originalTitle: originalTitle.flatMap(nonBlank).flatMap { $0 == name ? nil : $0 },
            overview: overview.flatMap(nonBlank),
            tagline: taglines?.first { nonBlank($0) != nil },
            genres: genres ?? [],
            officialRating: officialRating.flatMap(nonBlank),
            // Community: 0–10. Critic: 0–100 (Rotten Tomatoes style).
            ratings: Ratings(
                community: communityRating,
                critic: criticRating.map { Int($0.rounded()) },
            ),
            artwork: toArtwork(session.baseUrl),
            versions: (mediaSources ?? [])
                .map { $0.toMediaVersion(baseUrl: session.baseUrl, itemId: id) },
            runtime: runTimeTicks.map(ticksToDuration),
            userData: userWatched,
            people: (people ?? []).map { $0.toPerson(session.baseUrl) },
            chapters: chapterMarks(session.baseUrl, itemId: id),
            remoteTrailers: trailerLinks,
            externalIds: ExternalIds.fromProviders(providerIds ?? [:]),
        )
    }

    private var userWatched: UserData {
        guard let data = userData else { return .none }
        return UserData(
            played: data.played ?? false,
            isFavorite: data.isFavorite ?? false,
            resumePosition: data.playbackPositionTicks.flatMap {
                $0 > 0 ? ticksToDuration($0) : nil
            },
        )
    }

    private var trailerLinks: [RemoteTrailer] {
        (remoteTrailers ?? [])
            .compactMap { trailer in
                trailer.url.flatMap(nonBlank).map { RemoteTrailer(url: $0, name: trailer.name) }
            }
    }

    private func chapterMarks(_ baseUrl: String, itemId: String) -> [Chapter] {
        (chapters ?? []).enumerated()
            .map { index, chapter in
                Chapter(
                    start: ticksToDuration(chapter.startPositionTicks ?? 0),
                    name: chapter.name.flatMap(nonBlank),
                    imageUrl: chapter.imageTag.map {
                        "\(baseUrl)/Items/\(itemId)/Images/Chapter/\(index)?tag=\($0)"
                    },
                )
            }
    }

    /// A bonus video → `Extra`. `fallback` is its kind when the server doesn't say (local
    /// trailers).
    func toExtra(_ baseUrl: String, fallback: ExtraKind = .other) -> Extra {
        let kind: ExtraKind =
            switch extraType {
                case "Trailer": .trailer
                case "BehindTheScenes": .behindTheScenes
                case "Featurette": .featurette
                case "DeletedScene": .deletedScene
                case "Interview": .interview
                case "Scene", "Sample": .scene
                case "Short": .short
                case "Clip": .clip
                case nil: fallback
                default: .other
            }
        return Extra(
            id: jellyfinId(id) ?? "",
            name: name ?? "",
            kind: kind,
            runtime: runTimeTicks.map(ticksToDuration),
            artwork: asStill(toArtwork(baseUrl)),
        )
    }

    /// The item's pictures, see `Artwork`. A URL is only made when the server sent that picture's
    /// tag, so there are no guessed URLs that 404 (a guessed "/Items/null/…" once gave a card no
    /// picture). The tag also busts caches when the picture changes. Images need no token.
    func toArtwork(_ baseUrl: String) -> Artwork {
        let tags = imageTags ?? [:]
        let own = imageUrl(baseUrl, id, "Primary", tags["Primary"])
        // An episode's own Primary is a 16:9 still, so its poster is the series'.
        let episode = type == "Episode"
        let posterTag = episode ? seriesPrimaryImageTag : tags["Primary"]
        return Artwork(
            poster: episode ? imageUrl(baseUrl, seriesId, "Primary", seriesPrimaryImageTag) : own,
            backdrop: imageUrl(baseUrl, id, "Backdrop", backdropImageTags?.first)
                ?? imageUrl(
                    baseUrl,
                    parentBackdropItemId,
                    "Backdrop",
                    parentBackdropImageTags?.first,
                ),
            thumb: imageUrl(baseUrl, id, "Thumb", tags["Thumb"])
                ?? (episode ? own : nil)
                    ?? imageUrl(baseUrl, parentThumbItemId, "Thumb", parentThumbImageTag),
            logo: imageUrl(baseUrl, id, "Logo", tags["Logo"])
                ?? imageUrl(baseUrl, parentLogoItemId, "Logo", parentLogoImageTag),
            banner: imageUrl(baseUrl, id, "Banner", tags["Banner"]),
            posterColor: posterTag.flatMap { imageBlurHashes?["Primary"]?[$0] }?.blurHashAverage(),
        )
    }

    private func imageUrl(_ baseUrl: String, _ itemId: String?, _ type: String, _ tag: String?)
        -> String?
    {
        guard let itemId = jellyfinId(itemId), let tag else { return nil }
        return "\(baseUrl)/Items/\(itemId)/Images/\(type)?tag=\(tag)"
    }

    /// An extra's pictures with its own frame as the `Artwork.thumb`: a video's Primary is a
    /// screenshot from it (in `Artwork.poster` here), where the backdrop is the movie's.
    private func asStill(_ artwork: Artwork) -> Artwork {
        var still = artwork
        still.thumb = artwork.poster ?? artwork.thumb
        return still
    }

    /// The kinds we show; nil for the rest (music, folders, collections, seasons…).
    private var itemType: ItemType? {
        switch type {
            case "Movie": .movie
            case "Series": .series
            case "Episode": .episode
            // Extras: local trailers are Trailers, special features plain Videos.
            case "Trailer", "Video": .video
            default: nil
        }
    }
}

extension BaseItemPerson {
    func toPerson(_ baseUrl: String) -> Person {
        let id = jellyfinId(id) ?? ""
        let kind: PersonKind =
            switch type {
                case "Actor", "GuestStar": .actor
                case "Director": .director
                case "Writer": .writer
                case "Producer": .producer
                default: .other
            }
        return Person(
            id: id,
            name: name ?? "",
            kind: kind,
            role: role.flatMap(nonBlank),
            imageUrl: primaryImageTag.map { "\(baseUrl)/Items/\(id)/Images/Primary?tag=\($0)" },
        )
    }
}

/// Jellyfin times are in ticks: 10,000 per millisecond.
private func ticksToDuration(_ ticks: Int64) -> Duration { .milliseconds(ticks / 10_000) }

/// The text, or nil when it is only spaces.
func nonBlank(_ text: String) -> String? { text.allSatisfy(\.isWhitespace) ? nil : text }
