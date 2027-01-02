import CoreBasics
import SdkApi

/// Browsing a Plex server, as `sessionProvider`'s user.
public struct PlexLibraryApi: LibraryApi {
    /// Items per Home row: more than a row loops from (MediaRowDefaults.LoopFrom), so none repeat
    /// on screen.
    private static let homeRowSize = 20

    /// Plex's type number for episodes (in a show section's /all).
    private static let plexEpisodeType = 4

    /// What Recently Added asks for: it lists new episodes as their season, which the app skips.
    private static let recentRequestSize = 60

    private let client: PlexClient
    private let sessionProvider: SessionProvider
    /// Called when the server rejects this session's token (401): the session graph ends it.
    private let onUnauthorized: @Sendable () async -> Void
    /// The ratings Plex is asked to leave out (none without a ceiling).
    private let excluded: [String]
    /// The browser this runs in, as Plex names it ("Chrome"): Plex picks what to convert to by
    /// that. Nil anywhere else.
    private let browserName: @Sendable () async -> String?

    /// `ceiling`: lists only titles rated up to it (Plex leaves out the ratings above; unrated ones
    /// stay); nil: all.
    public init(
        client: PlexClient,
        sessionProvider: @escaping SessionProvider,
        onUnauthorized: @escaping @Sendable () async -> Void,
        ceiling: RatingCeiling? = nil,
        browserName: @escaping @Sendable () async -> String? = { nil },
    ) {
        self.client = client
        self.sessionProvider = sessionProvider
        self.onUnauthorized = onUnauthorized
        excluded = ceiling?.excluded ?? []
        self.browserName = browserName
    }

    /// `block` as the signed-in session, failures as errors (see PlexClient.run); a 401 calls
    /// `onUnauthorized`.
    private func run<Value: Sendable>(_ block: (Session) async throws -> Value) async -> ApiResult<
        Value
    > {
        await client.run(sessionProvider, block).onUnauthorized(onUnauthorized)
    }

    public func libraries() async -> ApiResult<[Library]> {
        await run { session in
            // Movie and show libraries only: music, photos… are left out.
            try await client.server(session).libraryApi.getSections().content
                .compactMap { section in
                    guard !section.key.isBlank else { return nil }
                    return client.toLibraryType(section.type)
                        .map { Library(id: section.key, name: section.title, type: $0) }
                }
        }
    }

    public func items(library: Library, startIndex: Int, limit: Int) async -> ApiResult<[MediaItem]>
    {
        await run { session in
            let page = try await client.server(session).libraryApi
                .getSectionItems(
                    sectionKey: library.id,
                    start: startIndex,
                    size: limit,
                    excludedRatings: excluded,
                )
                .content
            return mediaItems(page, session: session, libraryId: library.id)
        }
    }

    /// Movies, shows and episodes only: Plex's search also finds clips (extras), which have no
    /// page.
    public func search(query: String) async -> ApiResult<[MediaItem]> {
        await run { session in
            let found = try await client.server(session).searchApi.search(query: query, limit: 50)
                .content
            return mediaItems(found, session: session).filter { $0.type != .video }
        }
    }

    public func details(itemId: String) async -> ApiResult<MediaItem> {
        await run { session in
            // The single-item call has every field, its Media (versions) with their streams
            // included.
            let item = try await client.server(session).libraryApi.getMetadata(ratingKey: itemId)
                .content
            guard
                let mediaItem = item.flatMap({
                    client.toMediaItem($0, session: session, libraryId: nil)
                })
            else {
                throw ApiError.notFound(what: "Item \(itemId)")
            }
            return mediaItem
        }
    }

    /// The version's file as it is; nil when Plex names no file.
    private func directStream(
        _ media: PlexMedia,
        server: PlexApiClient,
        headers: [String: String],
    ) throws -> PlaybackStream? {
        guard let key = media.part.first?.key else { return nil }
        return PlaybackStream(
            method: .directPlay,
            format: .file,
            url: try server.partUrl(key),
            headers: headers,
            container: media.container,
        )
    }

    /// Direct play (the version's file as it is), then Plex's HLS stream (copying what this device
    /// plays, re-encoding the rest). Plex doesn't take a device profile here, so direct play is
    /// always offered first; if this box can't play it, the player falls back to the next. Headers:
    /// the same as our API calls (client identifier, product, device…, token).
    public func possibleStreams(
        itemId: String,
        versionId: String?,
        audioId: String?,
        subtitleId: String?,
    ) async -> ApiResult<[PlaybackStream]> {
        await run { session in
            let server = client.server(session)
            guard let item = try await server.libraryApi.getMetadata(ratingKey: itemId).content
            else {
                throw ApiError.notFound(what: "Item \(itemId)")
            }
            let index = item.media.firstIndex { String($0.id) == versionId } ?? 0
            guard item.media.indices.contains(index) else {
                throw ApiError.notFound(what: "A version of \(itemId)")
            }
            let media = item.media[index]
            let headers = server.requestHeaders()
            let playSessionId = UUID().uuidString.lowercased()
            // Both, always, so either can be picked: the file as it is, then Plex's HLS stream.
            var streams: [PlaybackStream] = []
            if let direct = try directStream(media, server: server, headers: headers) {
                streams.append(direct)
            }
            var transcodeHeaders = headers
            transcodeHeaders["X-Plex-Session-Identifier"] = playSessionId
            if let name = await browserName() { transcodeHeaders["X-Plex-Platform"] = name }
            streams.append(
                PlaybackStream(
                    method: .transcode,
                    format: .hls,
                    url: try server.transcodeUrl(
                        ratingKey: itemId,
                        mediaIndex: index,
                        audioStreamId: audioId,
                        subtitleStreamId: subtitleId,
                        session: playSessionId,
                    ),
                    headers: transcodeHeaders,
                    playSessionId: playSessionId,
                )
            )
            return streams
        }
    }

    public func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> {
        await run { session in
            mediaItems(
                try await client.server(session).libraryApi
                    .getSimilar(ratingKey: itemId, count: limit).content,
                session: session,
            )
        }
    }

    public func episodes(seriesId: String) async -> ApiResult<[MediaItem]> {
        await run { session in
            mediaItems(
                try await client.server(session).libraryApi.getAllEpisodes(showKey: seriesId)
                    .content,
                session: session,
            )
        }
    }

    public func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        await neighbour(episodeId: episodeId, offset: 1)
    }

    public func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        await neighbour(episodeId: episodeId, offset: -1)
    }

    /// Its show's episodes in order, and the one `offset` places from it.
    private func neighbour(episodeId: String, offset: Int) async -> ApiResult<MediaItem?> {
        await run { session -> MediaItem? in
            let library = client.server(session).libraryApi
            guard
                let showKey = try await library.getMetadata(ratingKey: episodeId).content?
                    .grandparentRatingKey
            else { return nil }
            let episodes = try await library.getAllEpisodes(showKey: showKey).content
            guard let index = episodes.firstIndex(where: { $0.ratingKey == episodeId }),
                episodes.indices.contains(index + offset)
            else { return nil }
            return client.toMediaItem(episodes[index + offset], session: session, libraryId: nil)
        }
    }

    public func extras(itemId: String) async -> ApiResult<[Extra]> {
        await run { session in
            try await client.server(session).libraryApi.getExtras(ratingKey: itemId).content
                .compactMap { client.toExtra($0, session: session) }
        }
    }

    public func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> {
        await run { session in
            try await client.server(session).libraryApi
                .setWatched(ratingKey: itemId, watched: played)
        }
        .map { _ in () }
    }

    /// Plex has no favourites on the server (its Watchlist is a plex.tv account feature).
    public func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> {
        .error(.notSupported(what: "keep favourites"))
    }

    public func favorites() async -> ApiResult<[MediaItem]> {
        .error(.notSupported(what: "keep favourites"))
    }

    /// `count` at random from each section of the kind, then `count` of those at random.
    public func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        await run { session in
            let items = try await fromEverySection(of: type, session: session) {
                library,
                sectionKey in
                try await library.getRandomSectionItems(
                    sectionKey: sectionKey,
                    count: count,
                    excludedRatings: excluded,
                )
                .content
            }
            return Array(items.shuffled().prefix(count))
        }
    }

    public func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> {
        await run { session in
            let items = try await fromEverySection(of: .shows, session: session) {
                library,
                sectionKey in
                try await library.getRandomSectionItems(
                    sectionKey: sectionKey,
                    count: count,
                    type: Self.plexEpisodeType,
                    excludedRatings: excluded,
                )
                .content
            }
            return Array(items.shuffled().prefix(count))
        }
    }

    /// Each section of the kind, all at once, then merged A–Z by Plex's sort titles.
    public func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> {
        await run { session in
            try await fromEverySection(of: type, session: session) { library, sectionKey in
                try await library.getAllSectionItems(
                    sectionKey: sectionKey,
                    excludedRatings: excluded,
                )
            }
            .sortedByTitle()
        }
    }

    /// Plex's timeline: playing / paused while it runs, stopped at the end. A stopped server stream
    /// (its `PlaybackStream.playSessionId` is the `session` its URL was made with) has its
    /// transcode stopped too: Plex would keep it running.
    public func reportPlayback(report: PlaybackReport) async -> ApiResult<Void> {
        await run { session in
            let state = report.event == .stopped ? "stopped" : report.paused ? "paused" : "playing"
            let server = client.server(session)
            if report.event == .stopped, report.stream.method != .directPlay,
                let transcode = report.stream.playSessionId
            {
                // As well as it can: the report goes either way.
                _ = try? await server.libraryApi.stopTranscode(session: transcode)
            }
            try await server.libraryApi.reportTimeline(
                ratingKey: report.itemId,
                state: state,
                timeMs: wholeMilliseconds(report.position),
                durationMs: report.duration.map(wholeMilliseconds),
            )
        }
        .map { _ in () }
    }

    public func fetchHome() async -> ApiResult<Shelves> {
        await run { session in
            // Both at once, in their own scope (see JellyfinLibraryApi.fetchHome).
            let library = client.server(session).libraryApi
            async let onDeck = library.getOnDeck(size: Self.homeRowSize)
            async let recent = library.getRecentlyAdded(size: Self.recentRequestSize)
            let continueWatching = mediaItems(try await onDeck.content, session: session)
            let latest = Array(
                mediaItems(try await recent.content, session: session).prefix(Self.homeRowSize)
            )
            return shelvesOf((.continueWatching, continueWatching), (.latest, latest))
        }
    }

    private func mediaItems(_ list: [PlexMetadata], session: Session, libraryId: String? = nil)
        -> [MediaItem]
    {
        list.compactMap { client.toMediaItem($0, session: session, libraryId: libraryId) }
    }

    /// What `read` gets from each section of the kind, all at once, in the sections' order. Any one
    /// failing fails it all.
    private func fromEverySection(
        of type: LibraryType,
        session: Session,
        read:
            @escaping @Sendable (PlexLibraryOperations, _ sectionKey: String) async throws ->
            [PlexMetadata],
    ) async throws -> [MediaItem] {
        let library = client.server(session).libraryApi
        let sections = try await library.getSections().content
            .filter { !$0.key.isBlank && client.toLibraryType($0.type) == type }
        return try await withThrowingTaskGroup(of: (Int, [MediaItem]).self) { group in
            for (position, section) in sections.enumerated() {
                group.addTask {
                    (
                        position,
                        mediaItems(
                            try await read(library, section.key),
                            session: session,
                            libraryId: section.key,
                        ),
                    )
                }
            }
            var bySection = [[MediaItem]](repeating: [], count: sections.count)
            for try await (position, items) in group { bySection[position] = items }
            return bySection.flatMap { $0 }
        }
    }

    private func wholeMilliseconds(_ duration: Duration) -> Int64 {
        duration.components.seconds * 1000 + duration.components.attoseconds / 1_000_000_000_000_000
    }
}
