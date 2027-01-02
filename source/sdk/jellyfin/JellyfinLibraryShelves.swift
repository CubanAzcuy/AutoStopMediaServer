import SdkApi

/// Whole libraries, favorites, random picks and playback reports.
extension JellyfinLibraryApi {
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
}
