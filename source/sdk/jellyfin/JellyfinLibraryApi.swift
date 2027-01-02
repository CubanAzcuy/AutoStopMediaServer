import SdkApi

/// Jellyfin positions are in ticks: 10,000 to a millisecond.
private let ticksPerMillisecond: Int64 = 10_000

/// Items per Home row: more than a row loops from (MediaRowDefaults.LoopFrom), so none repeat on
/// screen.
private let homeRowSize = 20

/// What Latest asks for: Jellyfin limits before it groups episodes into their show, so 12 new
/// episodes of one show come back as 1 item. Ask for plenty, keep `homeRowSize`.
private let latestRequestSize = 100

/// Titles asked for at a time by `fetchAll`.
private let pageSize = 200

/// Titles a search gives at most.
private let searchSize = 50

/// The kinds we show (see ItemType).
private let shownKinds = ["Movie", "Series", "Episode"]

/// The picture kinds `Artwork` uses: ask for their tags.
private let imageTypes = ["Primary", "Backdrop", "Thumb", "Logo", "Banner"]

/// Browsing a Jellyfin server, as `sessionProvider`'s user. Movies, shows and episodes only.
public struct JellyfinLibraryApi: LibraryApi {
    let client: JellyfinClient
    let sessionProvider: SessionProvider
    /// Called when the server rejects this session's token (401): the session ends.
    private let onUnauthorized: @Sendable () async -> Void
    /// Lists only titles rated up to it (Jellyfin's maxOfficialRating; unrated ones stay); nil:
    /// all.
    private let ceiling: RatingCeiling?

    public init(
        client: JellyfinClient,
        sessionProvider: @escaping SessionProvider,
        onUnauthorized: @escaping @Sendable () async -> Void,
        ceiling: RatingCeiling? = nil,
    ) {
        self.client = client
        self.sessionProvider = sessionProvider
        self.onUnauthorized = onUnauthorized
        self.ceiling = ceiling
    }

    public func libraries() async -> ApiResult<[Library]> {
        await run { session in
            let views = try await client.operations(session).getUserViews(userId: userUuid(session))
            return (views.items ?? [])
                .compactMap { view in
                    // Movie and show libraries only: music, books, mixed folders… are left out.
                    let type: LibraryType? =
                        switch view.collectionType {
                            case "movies": .movies
                            case "tvshows": .shows
                            default: nil
                        }
                    guard let type, let id = jellyfinId(view.id) else { return nil }
                    return Library(id: id, name: view.name ?? "", type: type)
                }
        }
    }

    public func items(library: Library, startIndex: Int, limit: Int) async -> ApiResult<[MediaItem]>
    {
        await run { session in
            var query = try listQuery(session)
            query.parentId = try library.id.toUUIDString()
            query.startIndex = startIndex
            query.limit = limit
            query.recursive = true
            query.includeItemTypes = [itemKind(library.type)]
            return try await items(query, session: session, libraryId: library.id)
        }
    }

    public func search(query searchTerm: String) async -> ApiResult<[MediaItem]> {
        await run { session in
            var query = try listQuery(session)
            query.searchTerm = searchTerm
            query.recursive = true
            query.limit = searchSize
            query.includeItemTypes = shownKinds
            return try await items(query, session: session, libraryId: nil)
        }
    }

    public func details(itemId: String) async -> ApiResult<MediaItem> {
        await run { session in
            // The single-item call returns every field, media sources and their streams included.
            let item = try await client.operations(session)
                .getItem(itemId: itemId.toUUIDString(), userId: userUuid(session))
            guard let mediaItem = item.toMediaItem(session, libraryId: nil) else {
                throw ApiError.notFound(what: "Item \(itemId)")
            }
            return mediaItem
        }
    }

    public func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> {
        await run { session in
            let similar = try await client.operations(session)
                .getSimilarItems(
                    itemId: itemId.toUUIDString(),
                    userId: userUuid(session),
                    limit: limit,
                    fields: listFields,
                )
            return (similar.items ?? []).compactMap { $0.toMediaItem(session, libraryId: nil) }
        }
    }

    public func episodes(seriesId: String) async -> ApiResult<[MediaItem]> {
        await run { session in
            var query = try episodesQuery(session)
            query.enableUserData = true
            let episodes = try await client.operations(session)
                .getEpisodes(seriesId: seriesId.toUUIDString(), query: query)
            return (episodes.items ?? []).compactMap { $0.toMediaItem(session, libraryId: nil) }
        }
    }

    public func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        await neighbour(episodeId, offset: 1)
    }

    public func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> {
        await neighbour(episodeId, offset: -1)
    }

    /// The episode `offset` places from `episodeId` (Jellyfin's adjacentTo: the one before, it, the
    /// one after).
    private func neighbour(_ episodeId: String, offset: Int) async -> ApiResult<MediaItem?> {
        await run { session in
            let operations = client.operations(session)
            let episode = try await operations.getItem(
                itemId: episodeId.toUUIDString(),
                userId: userUuid(session),
            )
            guard let seriesId = jellyfinId(episode.seriesId) else { return nil }
            var query = try episodesQuery(session)
            query.adjacentTo = jellyfinId(episode.id)
            let around =
                try await operations.getEpisodes(seriesId: seriesId, query: query).items ?? []
            guard let index = around.firstIndex(where: { jellyfinId($0.id) == query.adjacentTo }),
                around.indices.contains(index + offset)
            else { return nil }
            return around[index + offset].toMediaItem(session, libraryId: nil)
        }
    }

    public func extras(itemId: String) async -> ApiResult<[Extra]> {
        // Trailers that are files on the server, then the rest (featurettes, deleted scenes…).
        await run { session in
            let operations = client.operations(session)
            let uuid = try itemId.toUUIDString()
            let userId = try userUuid(session)
            async let trailers = operations.getLocalTrailers(itemId: uuid, userId: userId)
            async let features = operations.getSpecialFeatures(itemId: uuid, userId: userId)
            return try await trailers.map { $0.toExtra(session.baseUrl, fallback: .trailer) }
                + features.map { $0.toExtra(session.baseUrl) }
        }
    }

    public func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> {
        await run { session in
            try await client.operations(session)
                .markPlayedItem(
                    itemId: itemId.toUUIDString(),
                    userId: userUuid(session),
                    played: played,
                )
        }
    }

    public func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> {
        await run { session in
            try await client.operations(session)
                .markFavoriteItem(
                    itemId: itemId.toUUIDString(),
                    userId: userUuid(session),
                    favorite: favorite,
                )
        }
    }

    /// Every item of the kind, recursively from the user's root, sorted by the server. `pageSize`
    /// at a time: one reply with everything (each file's tracks included) can be more than the
    /// app's memory. Of the tracks only the video is kept, for the badges; `details` has them all.
    public func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> {
        await run { session in
            var titles: [MediaItem] = []
            var query = try listQuery(session)
            query.startIndex = 0
            query.limit = pageSize
            query.recursive = true
            query.includeItemTypes = [itemKind(type)]
            query.sortBy = ["SortName"]
            query.sortOrder = ["Ascending"]
            var pageCount = 0
            repeat {
                let page = try await client.operations(session).getItems(query).items ?? []
                titles += page.compactMap {
                    $0.toMediaItem(session, libraryId: nil).map(withVideoOnly)
                }
                pageCount = page.count
                query.startIndex = (query.startIndex ?? 0) + page.count
            } while pageCount == pageSize
            // Titles added while it was reading can move one onto the next page as well.
            var seen = Set<String>()
            return titles.filter { seen.insert($0.id).inserted }
        }
    }

    private func withVideoOnly(_ item: MediaItem) -> MediaItem {
        var trimmed = item
        trimmed.versions = item.versions.map { version in
            var videoOnly = version
            videoOnly.audio = []
            videoOnly.subtitles = []
            return videoOnly
        }
        return trimmed
    }

    public func favorites() async -> ApiResult<[MediaItem]> {
        await run { session in
            var query = try listQuery(session)
            query.recursive = true
            query.isFavorite = true
            query.includeItemTypes = ["Movie", "Series"]
            return try await items(query, session: session, libraryId: nil)
        }
    }

    public func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        await random(itemKind(type), count: count)
    }

    public func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> {
        await random("Episode", count: count)
    }

    private func random(_ kind: String, count: Int) async -> ApiResult<[MediaItem]> {
        await run { session in
            var query = try listQuery(session)
            query.recursive = true
            query.includeItemTypes = [kind]
            query.sortBy = ["Random"]
            query.limit = count
            return try await items(query, session: session, libraryId: nil)
        }
    }

    /// Jellyfin's playback reports: start, progress (also pause / play), stopped. Positions in
    /// ticks.
    public func reportPlayback(report: PlaybackReport) async -> ApiResult<Void> {
        await run { session in
            let operations = client.operations(session)
            let itemId = try report.itemId.toUUIDString()
            let ticks = milliseconds(report.position) * ticksPerMillisecond
            let state = PlaybackStateInfo(
                itemId: itemId,
                mediaSourceId: report.versionId,
                audioStreamIndex: report.audioId.flatMap { Int($0) },
                subtitleStreamIndex: report.subtitleId.flatMap { Int($0) } ?? -1,
                isPaused: report.paused,
                positionTicks: ticks,
                playMethod: playMethodName(report.stream.method),
                playSessionId: report.stream.playSessionId,
            )
            switch report.event {
                case .started: try await operations.reportPlaybackStart(state)
                case .progress: try await operations.reportPlaybackProgress(state)
                case .stopped:
                    try await operations.reportPlaybackStopped(
                        PlaybackStopInfo(
                            itemId: itemId,
                            mediaSourceId: report.versionId,
                            positionTicks: ticks,
                            playSessionId: report.stream.playSessionId,
                        )
                    )
            }
        }
    }

    public func fetchHome() async -> ApiResult<Shelves> {
        // Both requests run at once, it waits for both, and a failure cancels the other and comes
        // back as an error.
        await run { session in
            let operations = client.operations(session)
            var query = try listQuery(session)
            query.maxOfficialRating = nil
            query.includeItemTypes = ["Movie", "Episode"]
            query.limit = homeRowSize
            let resumeQuery = query
            query.limit = latestRequestSize
            let latestQuery = query
            async let resume = operations.getResumeItems(resumeQuery)
            async let latest = operations.getLatestMedia(latestQuery)
            let resumed = try await (resume.items ?? [])
                .compactMap { $0.toMediaItem(session, libraryId: nil) }
            let newest = try await latest.compactMap { $0.toMediaItem(session, libraryId: nil) }
                .prefix(homeRowSize)
            return shelvesOf((.continueWatching, resumed), (.latest, Array(newest)))
        }
    }

    func userUuid(_ session: Session) throws -> String? { try session.userId?.toUUIDString() }

    /// What most lists ask for.
    private func listQuery(_ session: Session) throws -> ItemsQuery {
        ItemsQuery(
            userId: try userUuid(session),
            maxOfficialRating: ceiling?.highest,
            fields: listFields,
            enableImageTypes: imageTypes,
        )
    }

    /// Episodes of a show aren't held to the rating ceiling.
    private func episodesQuery(_ session: Session) throws -> ItemsQuery {
        ItemsQuery(userId: try userUuid(session), fields: listFields, enableImageTypes: imageTypes)
    }

    private func items(_ query: ItemsQuery, session: Session, libraryId: String?) async throws
        -> [MediaItem]
    {
        let found = try await client.operations(session).getItems(query)
        return (found.items ?? []).compactMap { $0.toMediaItem(session, libraryId: libraryId) }
    }

    /// `block` as the signed-in session, failures as errors (see `JellyfinClient.run`). A 401 also
    /// calls `onUnauthorized`, so every call here can end a rejected session.
    func run<Value: Sendable>(_ block: (Session) async throws -> Value) async -> ApiResult<Value> {
        await client.run(sessionProvider, block).onUnauthorized(onUnauthorized)
    }
}

/// The Jellyfin kind a library type holds: movies, or shows (series).
private func itemKind(_ type: LibraryType) -> String {
    switch type {
        case .movies: "Movie"
        case .shows: "Series"
    }
}

/// Our `PlayMethod` as Jellyfin's, for playback reports.
private func playMethodName(_ method: PlayMethod) -> String {
    switch method {
        case .directPlay: "DirectPlay"
        case .directStream: "DirectStream"
        case .transcode: "Transcode"
    }
}

private func milliseconds(_ duration: Duration) -> Int64 {
    duration.components.seconds * 1000 + duration.components.attoseconds / 1_000_000_000_000_000
}
