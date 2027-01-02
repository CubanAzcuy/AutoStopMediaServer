import CoreBasics
import SdkApi

/// Favorites, random picks, whole libraries, playback reports and Home.
extension PlexLibraryApi {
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
}
