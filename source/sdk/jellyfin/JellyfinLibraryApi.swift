import SdkApi
/// Jellyfin positions are in ticks: 10,000 to a millisecond.
private let ticksPerMillisecond: Int64 = 10_000

/// Items per Home row: more than a row loops from (MediaRowDefaults.LoopFrom), so none repeat on screen.
private let homeRowSize = 20

/// What Latest asks for: Jellyfin limits before it groups episodes into their show, so 12 new episodes of one show come back as 1 item. Ask for
/// plenty, keep `homeRowSize`.
private let latestRequestSize = 100

/// Titles asked for at a time by `fetchAll`.
private let pageSize = 200

/// The bitrate asked for on the server's own network.
private let ownNetworkBitrate = 140_000_000

/// Titles a search gives at most.
private let searchSize = 50

/// The kinds we show (see ItemType).
private let shownKinds = ["Movie", "Series", "Episode"]

/// The picture kinds `Artwork` uses: ask for their tags.
private let imageTypes = ["Primary", "Backdrop", "Thumb", "Logo", "Banner"]

/// Browsing a Jellyfin server, as `sessionProvider`'s user. Movies, shows and episodes only.
public struct JellyfinLibraryApi: LibraryApi {
    private let client: JellyfinClient
    private let sessionProvider: SessionProvider
    /// Called when the server rejects this session's token (401): the session ends.
    private let onUnauthorized: @Sendable () async -> Void
    /// Lists only titles rated up to it (Jellyfin's maxOfficialRating; unrated ones stay); nil: all.
    private let ceiling: RatingCeiling?

    public init(client: JellyfinClient, sessionProvider: @escaping SessionProvider, onUnauthorized: @escaping @Sendable () async -> Void,
                ceiling: RatingCeiling? = nil) {
        self.client = client
        self.sessionProvider = sessionProvider
        self.onUnauthorized = onUnauthorized
        self.ceiling = ceiling
    }

    public func libraries() async -> ApiResult<[Library]> {
        await run { session in
            let views = try await client.operations(session).getUserViews(userId: userUuid(session))
            return (views.items ?? []).compactMap { view in
                // Movie and show libraries only: music, books, mixed folders… are left out.
                let type: LibraryType? = switch view.collectionType {
                case "movies": .movies
                case "tvshows": .shows
                default: nil
                }
                guard let type, let id = jellyfinId(view.id) else { return nil }
                return Library(id: id, name: view.name ?? "", type: type)
            }
        }
    }

    public func items(library: Library, startIndex: Int, limit: Int) async -> ApiResult<[MediaItem]> {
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
            let item = try await client.operations(session).getItem(itemId: itemId.toUUIDString(), userId: userUuid(session))
            guard let mediaItem = item.toMediaItem(session, libraryId: nil) else { throw ApiError.notFound(what: "Item \(itemId)") }
            return mediaItem
        }
    }

    public func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> {
        await run { session in
            let similar = try await client.operations(session).getSimilarItems(
                itemId: itemId.toUUIDString(), userId: userUuid(session), limit: limit, fields: listFields)
            return (similar.items ?? []).compactMap { $0.toMediaItem(session, libraryId: nil) }
        }
    }

    public func episodes(seriesId: String) async -> ApiResult<[MediaItem]> {
        await run { session in
            var query = try episodesQuery(session)
            query.enableUserData = true
            let episodes = try await client.operations(session).getEpisodes(seriesId: seriesId.toUUIDString(), query: query)
            return (episodes.items ?? []).compactMap { $0.toMediaItem(session, libraryId: nil) }
        }
    }

    public func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> { await neighbour(episodeId, offset: 1) }

    public func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> { await neighbour(episodeId, offset: -1) }

    /// The episode `offset` places from `episodeId` (Jellyfin's adjacentTo: the one before, it, the one after).
    private func neighbour(_ episodeId: String, offset: Int) async -> ApiResult<MediaItem?> {
        await run { session in
            let operations = client.operations(session)
            let episode = try await operations.getItem(itemId: episodeId.toUUIDString(), userId: userUuid(session))
            guard let seriesId = jellyfinId(episode.seriesId) else { return nil }
            var query = try episodesQuery(session)
            query.adjacentTo = jellyfinId(episode.id)
            let around = try await operations.getEpisodes(seriesId: seriesId, query: query).items ?? []
            guard let index = around.firstIndex(where: { jellyfinId($0.id) == query.adjacentTo }),
                  around.indices.contains(index + offset) else { return nil }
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
            try await client.operations(session).markPlayedItem(itemId: itemId.toUUIDString(), userId: userUuid(session), played: played)
        }
    }

    public func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> {
        await run { session in
            try await client.operations(session).markFavoriteItem(itemId: itemId.toUUIDString(), userId: userUuid(session), favorite: favorite)
        }
    }

    /// Every item of the kind, recursively from the user's root, sorted by the server. `pageSize` at a time: one reply with everything (each
    /// file's tracks included) can be more than the app's memory. Of the tracks only the video is kept, for the badges; `details` has them all.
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
                titles += page.compactMap { $0.toMediaItem(session, libraryId: nil).map(withVideoOnly) }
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

    public func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> { await random("Episode", count: count) }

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

    /// Jellyfin's playback reports: start, progress (also pause / play), stopped. Positions in ticks.
    public func reportPlayback(report: PlaybackReport) async -> ApiResult<Void> {
        await run { session in
            let operations = client.operations(session)
            let itemId = try report.itemId.toUUIDString()
            let ticks = milliseconds(report.position) * ticksPerMillisecond
            let state = PlaybackStateInfo(
                itemId: itemId, mediaSourceId: report.versionId, audioStreamIndex: report.audioId.flatMap { Int($0) },
                subtitleStreamIndex: report.subtitleId.flatMap { Int($0) } ?? -1, isPaused: report.paused, positionTicks: ticks,
                playMethod: playMethodName(report.stream.method), playSessionId: report.stream.playSessionId)
            switch report.event {
            case .started: try await operations.reportPlaybackStart(state)
            case .progress: try await operations.reportPlaybackProgress(state)
            case .stopped:
                try await operations.reportPlaybackStopped(PlaybackStopInfo(
                    itemId: itemId, mediaSourceId: report.versionId, positionTicks: ticks, playSessionId: report.stream.playSessionId))
            }
        }
    }

    public func fetchHome() async -> ApiResult<Shelves> {
        // Both requests run at once, it waits for both, and a failure cancels the other and comes back as an error.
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
            let resumed = try await (resume.items ?? []).compactMap { $0.toMediaItem(session, libraryId: nil) }
            let newest = try await latest.compactMap { $0.toMediaItem(session, libraryId: nil) }.prefix(homeRowSize)
            return shelvesOf((.continueWatching, resumed), (.latest, Array(newest)))
        }
    }

    /// Asks Jellyfin how this box can play the item: sends what it decodes (`deviceProfile`) and gets back, for the picked version, whether it can
    /// be played as it is and the URL of the server's stream. Both are always offered (direct play and the server's HLS stream), the one Jellyfin
    /// expects to work first.
    public func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?) async -> ApiResult<[PlaybackStream]> {
        await run { session in
            let headers = client.requestHeaders(accessToken: session.accessToken)
            let asked = StreamRequest(itemId: try itemId.toUUIDString(), versionId: versionId, audioId: audioId, subtitleId: subtitleId)
            let browser = await client.capabilities().browser != nil
            // A web page asks for no more than the network carries, as Jellyfin's own web client does.
            let limit = browser ? await bitrateLimit(session) : nil
            // A browser asks its three questions at once, so that opening waits for one answer's time and not for three.
            async let repackagedAnswer = spareInfo(session, asked, browser: browser, converting: false, limit: limit)
            async let convertedAnswer = spareInfo(session, asked, browser: browser, converting: true, limit: limit)
            let (source, playSessionId) = try await playbackInfo(session, asked, directPlay: true, limit: limit)
            let asItIs = directPlay(source, session: session, itemId: asked.itemId, playSessionId: playSessionId, headers: headers)
            // When the file plays as it is, Jellyfin offers nothing else: ask again without direct play for its HLS stream too (repackaged,
            // re-encoded only where it must), so it can be picked.
            var fromServer = serverStream(source, session: session, playSessionId: playSessionId, headers: headers)
            if fromServer == nil {
                var second = await repackagedAnswer
                if !browser { second = try? await playbackInfo(session, asked, directPlay: false, limit: limit) }
                if let (hlsSource, hlsSession) = second {
                    fromServer = serverStream(hlsSource, session: session, playSessionId: hlsSession, headers: headers)
                }
            }
            // Both, always, so either can be picked; whichever Jellyfin expects to work first (it plays first).
            var ordered = source.supportsDirectPlay == true ? [asItIs, fromServer] : [fromServer, asItIs]
            // For a browser one more to fall back on, as Jellyfin's web client asks after an error: everything encoded anew.
            if let (converted, convertedSession) = await convertedAnswer,
               var stream = serverStream(converted, session: session, playSessionId: convertedSession, headers: headers),
               stream.url != fromServer?.url {
                stream.converted = true
                ordered.append(stream)
            }
            // And the same made smaller, to pick by hand or step down to, of whichever stream is encoded anew.
            if browser, let anew = ordered.compactMap({ $0 }).last(where: { $0.method != .directPlay }) {
                ordered += smaller(anew)
            }
            return ordered.compactMap { $0 }
        }
    }

    /// One of the questions only a browser asks ahead; nil for another client, or when it wasn't answered.
    private func spareInfo(_ session: Session, _ asked: StreamRequest, browser: Bool, converting: Bool,
                           limit: Int?) async -> (MediaSourceInfo, String?)? {
        guard browser else { return nil }
        return try? await playbackInfo(session, asked, directPlay: false, converting: converting, limit: limit)
    }

    /// The converted stream again at less than it was made at, by its address: the server makes what the address asks for. Each
    /// has a play session of its own: Jellyfin names what it has converted after the session, not the size.
    private func smaller(_ stream: PlaybackStream) -> [PlaybackStream] {
        [(1080, 1920, 8), (720, 1280, 4), (480, 854, 2)].compactMap { height, width, megabits in
            guard let url = withPicture(stream.url, bitrate: megabits * 1_000_000, width: width, height: height) else { return nil }
            var less = stream
            less.playSessionId = stream.playSessionId.map { "\($0)-\(height)" }
            less.url = withSession(url, less.playSessionId)
            // Or the server may copy the picture after all.
            if !less.url.lowercased().contains("allowvideostreamcopy=false") { less.url += "&AllowVideoStreamCopy=false" }
            less.converted = true
            less.quality = "\(height)p, \(megabits) Mbps"
            less.height = height
            return less
        }
    }

    /// Jellyfin's DELETE /Videos/ActiveEncodings: ends the session's ffmpeg, which repackaging has too, and deletes what it made.
    /// The "stopped" report would end it as well, but says the viewer stopped.
    public func endConversion(playSessionId: String) async {
        try? await client.operations(sessionProvider()).stopEncoding(deviceId: client.deviceId, playSessionId: playSessionId)
    }

    /// What the network to the server carries, in bits a second; nil where it isn't measured: on the other platforms, and on the
    /// server's own network, which Jellyfin's web client takes to carry anything.
    public func downloadSpeed() async -> Int? {
        guard await client.capabilities().browser != nil else { return nil }
        let session = sessionProvider()
        if await isInNetwork(session) { return nil }
        return await measuredSpeed(session)
    }

    /// The most bits a second to ask for, as Jellyfin's web client (`detectBitrate` in its API client): 140 Mbps on the server's
    /// own network, else 0.7 of what a test download measured; nil: it couldn't be measured.
    private func bitrateLimit(_ session: Session) async -> Int? {
        if await isInNetwork(session) { return ownNetworkBitrate }
        return await measuredSpeed(session).map { $0 / 10 * 7 }
    }

    private func isInNetwork(_ session: Session) async -> Bool {
        let operations = client.operations(session)
        return await client.speeds.isInNetwork(of: session.baseUrl) { (try? await operations.getEndpointInfo())?.isInNetwork }
    }

    private func measuredSpeed(_ session: Session) async -> Int? {
        let http = client.http, headers = client.requestHeaders(accessToken: session.accessToken)
        return await client.speeds.speed(of: session.baseUrl) { await measureSpeed(http, baseUrl: session.baseUrl, headers: headers) }
    }

    /// Jellyfin's plan for playing an item on this box: the version's media source and the play session. Without `directPlay`, it plans a stream
    /// from the server even for a file the box could play as it is.
    private func playbackInfo(_ session: Session, _ asked: StreamRequest, directPlay: Bool,
                              converting: Bool = false, limit: Int? = nil) async throws -> (MediaSourceInfo, String?) {
        let profile = deviceProfile(await client.capabilities())
        let info = try await client.operations(session).getPostedPlaybackInfo(
            itemId: asked.itemId,
            data: PlaybackInfoDto(userId: userUuid(session), mediaSourceId: asked.versionId,
                                  audioStreamIndex: asked.audioId.flatMap { Int($0) }, subtitleStreamIndex: asked.subtitleId.flatMap { Int($0) },
                                  deviceProfile: profile, maxStreamingBitrate: limit ?? profile.maxStreamingBitrate, enableDirectPlay: directPlay,
                                  allowVideoStreamCopy: !converting, allowAudioStreamCopy: !converting))
        let source = (info.mediaSources ?? []).first { asked.versionId == nil || $0.id == asked.versionId }
        guard let source else { throw ApiError.notFound(what: "A version of \(asked.itemId)") }
        return (source, info.playSessionId)
    }

    /// The file as it is. Offered even when Jellyfin doesn't expect this box to play it (then it comes after the server's stream): it's still the
    /// user's pick.
    private func directPlay(_ source: MediaSourceInfo, session: Session, itemId: String, playSessionId: String?,
                            headers: [String: String]) -> PlaybackStream? {
        let url = client.operations(session).videoStreamUrl(itemId: itemId, mediaSourceId: source.id, playSessionId: playSessionId, tag: source.eTag)
        return PlaybackStream(method: .directPlay, format: .file, url: url, headers: headers, container: source.container,
                              playSessionId: playSessionId)
    }

    /// The server's stream, when it gave one: repackaged if the file only needs that (it says it supports direct stream), re-encoded otherwise.
    /// HLS when its protocol says so.
    private func serverStream(_ source: MediaSourceInfo, session: Session, playSessionId: String?, headers: [String: String]) -> PlaybackStream? {
        guard let path = source.transcodingUrl else { return nil }
        let required = (source.requiredHttpHeaders ?? [:]).compactMapValues { $0 }
        return PlaybackStream(
            method: source.supportsDirectStream == true ? .directStream : .transcode,
            format: source.transcodingSubProtocol?.lowercased() == "hls" ? .hls : .file,
            url: withoutToken(resolved(path, baseUrl: session.baseUrl)),
            headers: headers.merging(required) { _, fromServer in fromServer },
            container: source.transcodingContainer,
            playSessionId: playSessionId)
    }

    /// The server's path under its address (which may have a path of its own).
    private func resolved(_ path: String, baseUrl: String) -> String {
        if path.contains("://") && !path.hasPrefix("/") { return path }
        var base = baseUrl
        while base.hasSuffix("/") { base.removeLast() }
        return base + "/" + path.drop { $0 == "/" }
    }

    /// Jellyfin writes the token into its stream addresses; the player sends it in the header, so it is taken out.
    private func withoutToken(_ url: String) -> String {
        let parts = url.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return url }
        let kept = parts[1].split(separator: "&").filter { parameter in
            let name = parameter.prefix { $0 != "=" }.lowercased()
            return name != "apikey" && name != "api_key"
        }
        return kept.isEmpty ? String(parts[0]) : "\(parts[0])?\(kept.joined(separator: "&"))"
    }

    private func userUuid(_ session: Session) throws -> String? { try session.userId?.toUUIDString() }

    /// What most lists ask for.
    private func listQuery(_ session: Session) throws -> ItemsQuery {
        ItemsQuery(userId: try userUuid(session), maxOfficialRating: ceiling?.highest, fields: listFields, enableImageTypes: imageTypes)
    }

    /// Episodes of a show aren't held to the rating ceiling.
    private func episodesQuery(_ session: Session) throws -> ItemsQuery {
        ItemsQuery(userId: try userUuid(session), fields: listFields, enableImageTypes: imageTypes)
    }

    private func items(_ query: ItemsQuery, session: Session, libraryId: String?) async throws -> [MediaItem] {
        let found = try await client.operations(session).getItems(query)
        return (found.items ?? []).compactMap { $0.toMediaItem(session, libraryId: libraryId) }
    }

    /// `block` as the signed-in session, failures as errors (see `JellyfinClient.run`). A 401 also calls `onUnauthorized`, so every call here can
    /// end a rejected session.
    private func run<Value: Sendable>(_ block: (Session) async throws -> Value) async -> ApiResult<Value> {
        await client.run(sessionProvider, block).onUnauthorized(onUnauthorized)
    }
}

/// `url` asking for a picture of at most this; nil when it names no bitrate to lower.
func withPicture(_ url: String, bitrate: Int, width: Int, height: Int) -> String? {
    let parts = url.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
    guard parts.count == 2 else { return nil }
    var named = false
    var kept: [String] = parts[1].split(separator: "&").compactMap { parameter in
        let name = parameter.prefix { $0 != "=" }.lowercased()
        if name == "videobitrate" { named = true }
        return ["videobitrate", "maxwidth", "maxheight"].contains(name) ? nil : String(parameter)
    }
    guard named else { return nil }
    kept += ["VideoBitrate=\(bitrate)", "MaxWidth=\(width)", "MaxHeight=\(height)"]
    return "\(parts[0])?\(kept.joined(separator: "&"))"
}

/// `url` under another play session.
func withSession(_ url: String, _ id: String?) -> String {
    let parts = url.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
    guard let id, parts.count == 2 else { return url }
    let parameters = parts[1].split(separator: "&").map { parameter in
        parameter.prefix { $0 != "=" }.lowercased() == "playsessionid" ? "PlaySessionId=\(id)" : String(parameter)
    }
    return "\(parts[0])?\(parameters.joined(separator: "&"))"
}

/// What `possibleStreams` was asked for.
private struct StreamRequest: Sendable {
    let itemId: String
    let versionId: String?
    let audioId: String?
    let subtitleId: String?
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
