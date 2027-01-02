import SdkApi

/// What the server says about playing an item, and the direct stream.
extension JellyfinLibraryApi {
    /// Jellyfin's plan for playing an item on this box: the version's media source and the play
    /// session. Without `directPlay`, it plans a stream from the server even for a file the box
    /// could play as it is.
    func playbackInfo(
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
    func directPlay(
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

    /// The server's path under its address (which may have a path of its own).
    func resolved(_ path: String, baseUrl: String) -> String {
        if path.contains("://") && !path.hasPrefix("/") { return path }
        var base = baseUrl
        while base.hasSuffix("/") { base.removeLast() }
        return base + "/" + path.drop { $0 == "/" }
    }

    /// Jellyfin writes the token into its stream addresses; the player sends it in the header, so
    /// it is taken out.
    func withoutToken(_ url: String) -> String {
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

// A stream's address with another picture or play session.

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
