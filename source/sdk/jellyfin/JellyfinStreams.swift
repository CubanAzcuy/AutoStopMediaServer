import SdkApi

/// The bitrate asked for on the server's own network.
private let ownNetworkBitrate = 140_000_000

/// How an item is played: the streams the server offers for it, and what the network carries.
extension JellyfinLibraryApi {
    /// Asks Jellyfin how this box can play the item: sends what it decodes (`deviceProfile`) and
    /// gets back, for the picked version, whether it can be played as it is and the URL of the
    /// server's stream. Both are always offered (direct play and the server's HLS stream), the one
    /// Jellyfin expects to work first.
    public func possibleStreams(
        itemId: String,
        versionId: String?,
        audioId: String?,
        subtitleId: String?,
    ) async -> ApiResult<[PlaybackStream]> {
        await run { session in
            let asked = StreamRequest(
                itemId: try itemId.toUUIDString(),
                versionId: versionId,
                audioId: audioId,
                subtitleId: subtitleId,
            )
            return streams(try await ask(session, asked), of: asked.itemId, session: session)
        }
    }

    /// What the server says about playing the item: the plan with direct play, and the other plans
    /// asked for beside it.
    private func ask(_ session: Session, _ asked: StreamRequest) async throws -> StreamAnswers {
        let browser = await client.capabilities().browser != nil
        // A web page asks for no more than the network carries, as Jellyfin's own web client does.
        let limit = browser ? await bitrateLimit(session) : nil
        // A browser asks its three questions at once, so that opening waits for one answer's time
        // and not for three.
        async let repackagedAnswer = spareInfo(
            session,
            asked,
            browser: browser,
            converting: false,
            limit: limit,
        )
        async let convertedAnswer = spareInfo(
            session,
            asked,
            browser: browser,
            converting: true,
            limit: limit,
        )
        let first = try await playbackInfo(session, asked, directPlay: true, limit: limit)
        // When the file plays as it is, Jellyfin offers nothing else: ask again without direct play
        // for its HLS stream too (repackaged, re-encoded only where it must), so it can be picked.
        var second: (MediaSourceInfo, String?)?
        if first.0.transcodingUrl == nil {
            if browser {
                second = await repackagedAnswer
            } else {
                second = try? await playbackInfo(session, asked, directPlay: false, limit: limit)
            }
        }
        return StreamAnswers(
            first: first,
            second: second,
            converted: await convertedAnswer,
            browser: browser,
        )
    }

    private func streams(_ answers: StreamAnswers, of itemId: String, session: Session)
        -> [PlaybackStream]
    {
        let headers = client.requestHeaders(accessToken: session.accessToken)
        let (source, playSessionId) = answers.first
        let asItIs = directPlay(
            source,
            session: session,
            itemId: itemId,
            playSessionId: playSessionId,
            headers: headers,
        )
        let fromServer =
            serverStream(answered: answers.first, session: session, headers: headers)
            ?? serverStream(answered: answers.second, session: session, headers: headers)
        // Both, always, so either can be picked; whichever Jellyfin expects to work first (it plays
        // first).
        let both =
            source.supportsDirectPlay == true ? [asItIs, fromServer] : [fromServer, asItIs]
        let converted = serverStream(
            answered: answers.converted,
            session: session,
            headers: headers,
        )
        return offered(
            both,
            fromServer: fromServer,
            converted: converted,
            browser: answers.browser,
        )
    }

    /// `both`, and what a browser may fall back on or pick besides.
    private func offered(
        _ both: [PlaybackStream?],
        fromServer: PlaybackStream?,
        converted: PlaybackStream?,
        browser: Bool,
    ) -> [PlaybackStream] {
        var ordered = both.compactMap { $0 }
        // For a browser one more to fall back on, as Jellyfin's web client asks after an error:
        // everything encoded anew.
        if var stream = converted, stream.url != fromServer?.url {
            stream.converted = true
            ordered.append(stream)
        }
        // And the same made smaller, to pick by hand or step down to, of whichever stream is
        // encoded anew.
        if browser, let anew = ordered.last(where: { $0.method != .directPlay }) {
            ordered += smaller(anew)
        }
        return ordered
    }

    /// The server's stream in an answer to `playbackInfo`, when there was one.
    private func serverStream(
        answered: (MediaSourceInfo, String?)?,
        session: Session,
        headers: [String: String],
    ) -> PlaybackStream? {
        guard let (source, playSessionId) = answered else { return nil }
        return serverStream(
            source,
            session: session,
            playSessionId: playSessionId,
            headers: headers,
        )
    }

    /// One of the questions only a browser asks ahead; nil for another client, or when it wasn't
    /// answered.
    private func spareInfo(
        _ session: Session,
        _ asked: StreamRequest,
        browser: Bool,
        converting: Bool,
        limit: Int?,
    ) async -> (MediaSourceInfo, String?)? {
        guard browser else { return nil }
        return try? await playbackInfo(
            session,
            asked,
            directPlay: false,
            converting: converting,
            limit: limit,
        )
    }

    /// The converted stream again at less than it was made at, by its address: the server makes
    /// what the address asks for. Each has a play session of its own: Jellyfin names what it has
    /// converted after the session, not the size.
    private func smaller(_ stream: PlaybackStream) -> [PlaybackStream] {
        [(1080, 1920, 8), (720, 1280, 4), (480, 854, 2)]
            .compactMap { height, width, megabits in
                guard
                    let url = withPicture(
                        stream.url,
                        bitrate: megabits * 1_000_000,
                        width: width,
                        height: height,
                    )
                else { return nil }
                var less = stream
                less.playSessionId = stream.playSessionId.map { "\($0)-\(height)" }
                less.url = withSession(url, less.playSessionId)
                // Or the server may copy the picture after all.
                if !less.url.lowercased().contains("allowvideostreamcopy=false") {
                    less.url += "&AllowVideoStreamCopy=false"
                }
                less.converted = true
                less.quality = "\(height)p, \(megabits) Mbps"
                less.height = height
                return less
            }
    }

    /// Jellyfin's DELETE /Videos/ActiveEncodings: ends the session's ffmpeg, which repackaging has
    /// too, and deletes what it made. The "stopped" report would end it as well, but says the
    /// viewer stopped.
    public func endConversion(playSessionId: String) async {
        try? await client.operations(sessionProvider())
            .stopEncoding(deviceId: client.deviceId, playSessionId: playSessionId)
    }

    /// What the network to the server carries, in bits a second; nil where it isn't measured: on
    /// the other platforms, and on the server's own network, which Jellyfin's web client takes to
    /// carry anything.
    public func downloadSpeed() async -> Int? {
        guard await client.capabilities().browser != nil else { return nil }
        let session = sessionProvider()
        if await isInNetwork(session) { return nil }
        return await measuredSpeed(session)
    }

    /// The most bits a second to ask for, as Jellyfin's web client (`detectBitrate` in its API
    /// client): 140 Mbps on the server's own network, else 0.7 of what a test download measured;
    /// nil: it couldn't be measured.
    private func bitrateLimit(_ session: Session) async -> Int? {
        if await isInNetwork(session) { return ownNetworkBitrate }
        return await measuredSpeed(session).map { $0 / 10 * 7 }
    }

    private func isInNetwork(_ session: Session) async -> Bool {
        let operations = client.operations(session)
        return await client.speeds.isInNetwork(of: session.baseUrl) {
            (try? await operations.getEndpointInfo())?.isInNetwork
        }
    }

    private func measuredSpeed(_ session: Session) async -> Int? {
        let http = client.http
        let headers = client.requestHeaders(accessToken: session.accessToken)
        return await client.speeds.speed(of: session.baseUrl) {
            await measureSpeed(http, baseUrl: session.baseUrl, headers: headers)
        }
    }

    /// Jellyfin's plan for playing an item on this box: the version's media source and the play
    /// session. Without `directPlay`, it plans a stream from the server even for a file the box
    /// could play as it is.
    private func playbackInfo(
        _ session: Session,
        _ asked: StreamRequest,
        directPlay: Bool,
        converting: Bool = false,
        limit: Int? = nil,
    ) async throws -> (MediaSourceInfo, String?) {
        let profile = deviceProfile(await client.capabilities())
        let info = try await client.operations(session)
            .getPostedPlaybackInfo(
                itemId: asked.itemId,
                data: PlaybackInfoDto(
                    userId: userUuid(session),
                    mediaSourceId: asked.versionId,
                    audioStreamIndex: asked.audioId.flatMap { Int($0) },
                    subtitleStreamIndex: asked.subtitleId.flatMap { Int($0) },
                    deviceProfile: profile,
                    maxStreamingBitrate: limit ?? profile.maxStreamingBitrate,
                    enableDirectPlay: directPlay,
                    allowVideoStreamCopy: !converting,
                    allowAudioStreamCopy: !converting,
                ),
            )
        let source = (info.mediaSources ?? [])
            .first { asked.versionId == nil || $0.id == asked.versionId }
        guard let source else { throw ApiError.notFound(what: "A version of \(asked.itemId)") }
        return (source, info.playSessionId)
    }

    /// The file as it is. Offered even when Jellyfin doesn't expect this box to play it (then it
    /// comes after the server's stream): it's still the user's pick.
    private func directPlay(
        _ source: MediaSourceInfo,
        session: Session,
        itemId: String,
        playSessionId: String?,
        headers: [String: String],
    ) -> PlaybackStream? {
        let url = client.operations(session)
            .videoStreamUrl(
                itemId: itemId,
                mediaSourceId: source.id,
                playSessionId: playSessionId,
                tag: source.eTag,
            )
        return PlaybackStream(
            method: .directPlay,
            format: .file,
            url: url,
            headers: headers,
            container: source.container,
            playSessionId: playSessionId,
        )
    }

    /// The server's stream, when it gave one: repackaged if the file only needs that (it says it
    /// supports direct stream), re-encoded otherwise. HLS when its protocol says so.
    private func serverStream(
        _ source: MediaSourceInfo,
        session: Session,
        playSessionId: String?,
        headers: [String: String],
    ) -> PlaybackStream? {
        guard let path = source.transcodingUrl else { return nil }
        let required = (source.requiredHttpHeaders ?? [:]).compactMapValues { $0 }
        return PlaybackStream(
            method: source.supportsDirectStream == true ? .directStream : .transcode,
            format: source.transcodingSubProtocol?.lowercased() == "hls" ? .hls : .file,
            url: withoutToken(resolved(path, baseUrl: session.baseUrl)),
            headers: headers.merging(required) { _, fromServer in fromServer },
            container: source.transcodingContainer,
            playSessionId: playSessionId,
        )
    }

    /// The server's path under its address (which may have a path of its own).
    private func resolved(_ path: String, baseUrl: String) -> String {
        if path.contains("://") && !path.hasPrefix("/") { return path }
        var base = baseUrl
        while base.hasSuffix("/") { base.removeLast() }
        return base + "/" + path.drop { $0 == "/" }
    }

    /// Jellyfin writes the token into its stream addresses; the player sends it in the header, so
    /// it is taken out.
    private func withoutToken(_ url: String) -> String {
        let parts = url.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return url }
        let kept = parts[1].split(separator: "&")
            .filter { parameter in
                let name = parameter.prefix { $0 != "=" }.lowercased()
                return name != "apikey" && name != "api_key"
            }
        return kept.isEmpty ? String(parts[0]) : "\(parts[0])?\(kept.joined(separator: "&"))"
    }
}

/// `url` asking for a picture of at most this; nil when it names no bitrate to lower.
func withPicture(_ url: String, bitrate: Int, width: Int, height: Int) -> String? {
    let parts = url.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
    guard parts.count == 2 else { return nil }
    var named = false
    var kept: [String] = parts[1].split(separator: "&")
        .compactMap { parameter in
            let name = parameter.prefix { $0 != "=" }.lowercased()
            if name == "videobitrate" { named = true }
            return ["videobitrate", "maxwidth", "maxheight"].contains(name)
                ? nil : String(parameter)
        }
    guard named else { return nil }
    kept += ["VideoBitrate=\(bitrate)", "MaxWidth=\(width)", "MaxHeight=\(height)"]
    return "\(parts[0])?\(kept.joined(separator: "&"))"
}

/// `url` under another play session.
func withSession(_ url: String, _ id: String?) -> String {
    let parts = url.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
    guard let id, parts.count == 2 else { return url }
    let parameters = parts[1].split(separator: "&")
        .map { parameter in
            parameter.prefix { $0 != "=" }.lowercased() == "playsessionid"
                ? "PlaySessionId=\(id)" : String(parameter)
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

/// The server's plans for one request, each with its play session.
private struct StreamAnswers {
    let first: (MediaSourceInfo, String?)
    /// The plan without direct play, when the first has no stream from the server.
    let second: (MediaSourceInfo, String?)?
    let converted: (MediaSourceInfo, String?)?
    let browser: Bool
}
