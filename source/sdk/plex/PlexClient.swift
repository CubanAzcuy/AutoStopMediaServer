import SdkApi
import SwiftMultiplatformHttp

/// Our Plex client (sdk/plex), shared by the Plex APIs (server, library): one client,
/// plus the error mapping and model conversion they all use. Make one per app.
public struct PlexClient: Sendable {
    /// "The ", "A ", "An " at the start of a title (Plex's sort titles usually drop it already).
    private static let leadingArticles = ["the", "a", "an"]

    let plex: Plex

    public init(plex: Plex) {
        self.plex = plex
    }

    /// A client for `session`'s server, as its user.
    func server(_ session: Session) -> PlexApiClient {
        plex.createApi(baseUrl: session.baseUrl, accessToken: session.accessToken)
    }

    /// Runs one Plex call and turns any failure into an `ApiError`. `address` is named in
    /// "unreachable" errors.
    func call<Value: Sendable>(_ address: String?, _ block: () async throws -> Value) async
        -> ApiResult<Value>
    {
        do {
            return .content(try await block())
        } catch {
            return .error(toApiError(error, address: address))
        }
    }

    /// `block` as `sessions`'s current session, any failure as an `ApiError` (see `call`).
    /// `address` is named in "unreachable" errors: the session's server unless the call goes
    /// elsewhere (plex.tv).
    func run<Value: Sendable>(
        _ sessions: SessionProvider,
        address: String? = nil,
        _ block: (Session) async throws -> Value,
    ) async -> ApiResult<Value> {
        let session = sessions()
        return await call(address ?? session.baseUrl) { try await block(session) }
    }

    func toApiError(_ error: any Error, address: String?) -> ApiError {
        if let status = (error as? PlexException)?.status { return ApiError.fromStatus(status) }
        if let httpError = error as? HttpError {
            switch httpError {
                case .timeout: return .timeout()
                case .network(let words):
                    return ApiError.fromNetworkMessage(words, address: address)
                case .truncated:
                    return ApiError.fromNetworkMessage(
                        "the connection closed early",
                        address: address,
                    )
                case .invalidRequest:
                    return .unreachable(address: address, cause: "not a usable address")
                case .tooManyRedirects: return .unknown(cause: "too many redirects")
            }
        }
        return ApiError.fromNetwork(error) ?? .unknown(cause: String(describing: error))
    }

    /// The signed-in account is already through any PIN, so `UserProfile.requiresPin` is false.
    func toUserProfile(_ account: PlexAccount) -> UserProfile {
        UserProfile(
            id: String(account.id),
            name: account.title ?? account.username ?? "",
            requiresPin: false,
            imageUrl: account.thumb,
        )
    }

    /// Plex item → `MediaItem`; nil for kinds we don't show (music, photos, collections…), so lists
    /// use `compactMap`. Versions come from its Media list, which only the full item (`details`)
    /// has with streams.
    func toMediaItem(_ metadata: PlexMetadata, session: Session, libraryId: String?) -> MediaItem? {
        guard let itemType = toItemType(metadata.type), !metadata.ratingKey.isBlank else {
            return nil
        }
        let episode = itemType == .episode
        return MediaItem(
            id: metadata.ratingKey,
            name: metadata.title,
            year: metadata.year,
            type: itemType,
            libraryId: libraryId,
            sortName: withoutLeadingArticle(metadata.titleSort.nonBlank ?? metadata.title),
            seasonNumber: episode ? metadata.parentIndex : nil,
            episodeNumber: episode ? metadata.index : nil,
            seriesId: episode ? metadata.grandparentRatingKey : nil,
            originalTitle: metadata.originalTitle.nonBlank.flatMap {
                $0 == metadata.title ? nil : $0
            },
            overview: metadata.summary.nonBlank,
            tagline: metadata.tagline.nonBlank,
            genres: metadata.genres.map(\.tag).filter { !$0.isBlank },
            officialRating: metadata.contentRating.nonBlank,
            // Plex scores are both 0–10; critic goes to 0–100 to match Jellyfin.
            ratings: Ratings(
                community: metadata.audienceRating,
                critic: metadata.rating.map { Int(($0 * 10).rounded()) },
            ),
            artwork: toArtwork(metadata, session: session),
            versions: versions(metadata, session: session),
            runtime: metadata.duration.map { Duration.milliseconds($0) },
            userData: UserData(
                played: (metadata.viewCount ?? 0) > 0,
                resumePosition: metadata.viewOffset.flatMap {
                    $0 > 0 ? Duration.milliseconds($0) : nil
                },
            ),
            people: everyone(in: metadata, session: session),
            chapters: chapterMarks(metadata, session: session),
            externalIds: ExternalIds.fromGuids(metadata.guids.map(\.id)),
        )
    }

    private func versions(_ metadata: PlexMetadata, session: Session) -> [MediaVersion] {
        let server = server(session)
        return metadata.media.map { media in
            media.toMediaVersion(fileUrl: { try? server.partUrl($0) })
        }
    }

    /// Main cast first, then the crew.
    private func everyone(in metadata: PlexMetadata, session: Session) -> [Person] {
        toPeople(metadata.roles, session: session, kind: .actor)
            + toPeople(metadata.directors, session: session, kind: .director)
            + toPeople(metadata.writers, session: session, kind: .writer)
            + toPeople(metadata.producers, session: session, kind: .producer)
    }

    private func chapterMarks(_ metadata: PlexMetadata, session: Session) -> [Chapter] {
        metadata.chapters.map { chapter in
            Chapter(
                start: .milliseconds(chapter.startTimeOffset),
                name: chapter.tag.nonBlank,
                imageUrl: imageUrl(session, path: chapter.thumb),
            )
        }
    }

    /// An extra (Plex metadata with an extraType) → `Extra`; nil without an id.
    func toExtra(_ metadata: PlexMetadata, session: Session) -> Extra? {
        if metadata.ratingKey.isBlank { return nil }
        // Its own thumb is a frame from the video: the card's picture (the backdrop is the
        // movie's).
        var artwork = toArtwork(metadata, session: session)
        artwork.thumb = artwork.poster ?? artwork.thumb
        let kind: ExtraKind =
            switch metadata.extraType {
                case 1: .trailer
                case 2: .deletedScene
                case 3: .interview
                case 5: .behindTheScenes
                case 6: .scene
                case 10: .featurette
                case 11: .short
                default: .other
            }
        return Extra(
            id: metadata.ratingKey,
            name: metadata.title,
            kind: kind,
            runtime: metadata.duration.map { Duration.milliseconds($0) },
            artwork: artwork,
        )
    }

    private func toPeople(_ people: [PlexPerson], session: Session, kind: PersonKind) -> [Person] {
        people.filter { !$0.tag.isBlank }.map { toPerson($0, session: session, kind: kind) }
    }

    private func toPerson(_ person: PlexPerson, session: Session, kind: PersonKind) -> Person {
        Person(
            id: person.id.map { String($0) } ?? person.tag,
            name: person.tag,
            kind: kind,
            role: person.role.nonBlank,
            imageUrl: imageUrl(session, path: person.thumb),
        )
    }

    /// A Plex image path (or full URL, as people's photos often are) as a loadable URL. No token in
    /// it: whoever loads it adds the signed-in server's `X-Plex-Token` header.
    private func imageUrl(_ session: Session, path: String?) -> String? {
        guard let path, !path.isBlank else { return nil }
        let lowercased = path.lowercased()
        if lowercased.hasPrefix("http://") || lowercased.hasPrefix("https://") { return path }
        var base = session.baseUrl
        while base.hasSuffix("/") { base.removeLast() }
        return "\(base)/\(path.drop { $0 == "/" })"
    }

    /// The item's pictures, see `Artwork`.
    func toArtwork(_ metadata: PlexMetadata, session: Session) -> Artwork {
        // An episode's thumb is a 16:9 still, so its poster is the show's.
        let episode = metadata.type == "episode"
        return Artwork(
            poster: imageUrl(session, path: episode ? metadata.grandparentThumb : metadata.thumb),
            backdrop: imageUrl(session, path: metadata.art ?? metadata.grandparentArt),
            thumb: imageUrl(session, path: episode ? metadata.thumb : nil),
            logo: imageUrl(session, path: metadata.images.first { $0.type == "clearLogo" }?.url),
            banner: imageUrl(session, path: metadata.banner),
            posterColor: metadata.ultraBlurColors.flatMap(average),
        )
    }

    /// The four corner colours averaged (0xRRGGBB); nil if the server sent none.
    private func average(_ corners: PlexUltraBlurColors) -> Int? {
        let colors = [corners.topLeft, corners.topRight, corners.bottomLeft, corners.bottomRight]
            .compactMap { $0 }
            .compactMap { Int($0.hasPrefix("#") ? String($0.dropFirst()) : $0, radix: 16) }
        if colors.isEmpty { return nil }
        let channels = [16, 8, 0]
            .map { shift in colors.reduce(0) { $0 + (($1 >> shift) & 0xFF) } / colors.count }
        return (channels[0] << 16) | (channels[1] << 8) | channels[2]
    }

    /// Movie and show libraries; nil for the rest (music, photos…).
    func toLibraryType(_ type: String) -> LibraryType? {
        switch type {
            case "movie": .movies
            case "show": .shows
            default: nil
        }
    }

    /// The kinds we show; nil for the rest.
    private func toItemType(_ type: String?) -> ItemType? {
        switch type {
            case "movie": .movie
            case "show": .series
            case "episode": .episode
            // Extras (trailers, featurettes…) are clips.
            case "clip", "trailer": .video
            default: nil
        }
    }

    private func withoutLeadingArticle(_ title: String) -> String {
        for article in Self.leadingArticles where title.lowercased().hasPrefix(article) {
            let rest = title.dropFirst(article.count)
            if rest.first?.isWhitespace == true { return String(rest.drop(while: \.isWhitespace)) }
        }
        return title
    }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}

extension Optional where Wrapped == String {
    /// The text, or nil when there's nothing but spaces in it.
    var nonBlank: String? { flatMap { $0.isBlank ? nil : $0 } }
}
