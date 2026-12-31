import SdkApi

/// Jellyfin positions are in ticks: 10,000 to a millisecond.
private let ticksPerMillisecond: Int64 = 10_000

/// Playing an item: the streams the server offers, and the playback reports.
extension JellyfinLibraryApi {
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

    /// Asks Jellyfin how this box can play the item: sends what it decodes (`deviceProfile`) and gets back, for the picked version, whether it can
    /// be played as it is and the URL of the server's stream. Both are always offered (direct play and the server's HLS stream), the one Jellyfin
    /// expects to work first.
    public func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?) async -> ApiResult<[PlaybackStream]> {
        await run { session in
            let headers = client.requestHeaders(accessToken: session.accessToken)
            let asked = StreamRequest(itemId: try itemId.toUUIDString(), versionId: versionId, audioId: audioId, subtitleId: subtitleId)
            let (source, playSessionId) = try await playbackInfo(session, asked, directPlay: true)
            let asItIs = directPlay(source, session: session, itemId: asked.itemId, playSessionId: playSessionId, headers: headers)
            // When the file plays as it is, Jellyfin offers nothing else: ask again without direct play for its HLS stream too (repackaged,
            // re-encoded only where it must), so it can be picked.
            var fromServer = serverStream(source, session: session, playSessionId: playSessionId, headers: headers)
            if fromServer == nil, let (hlsSource, hlsSession) = try? await playbackInfo(session, asked, directPlay: false) {
                fromServer = serverStream(hlsSource, session: session, playSessionId: hlsSession, headers: headers)
            }
            // Both, always, so either can be picked; whichever Jellyfin expects to work first (it plays first).
            let ordered = source.supportsDirectPlay == true ? [asItIs, fromServer] : [fromServer, asItIs]
            return ordered.compactMap { $0 }
        }
    }

    /// Jellyfin's plan for playing an item on this box: the version's media source and the play session. Without `directPlay`, it plans a stream
    /// from the server even for a file the box could play as it is.
    private func playbackInfo(_ session: Session, _ asked: StreamRequest, directPlay: Bool) async throws -> (MediaSourceInfo, String?) {
        let profile = deviceProfile(await client.capabilities())
        let info = try await client.operations(session).getPostedPlaybackInfo(
            itemId: asked.itemId,
            data: PlaybackInfoDto(userId: userUuid(session), mediaSourceId: asked.versionId,
                                  audioStreamIndex: asked.audioId.flatMap { Int($0) }, subtitleStreamIndex: asked.subtitleId.flatMap { Int($0) },
                                  deviceProfile: profile, maxStreamingBitrate: profile.maxStreamingBitrate, enableDirectPlay: directPlay))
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
}

/// What `possibleStreams` was asked for.
private struct StreamRequest: Sendable {
    let itemId: String
    let versionId: String?
    let audioId: String?
    let subtitleId: String?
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
