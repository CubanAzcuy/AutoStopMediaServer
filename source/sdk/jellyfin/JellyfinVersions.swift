import SdkApi

/// The fields lists ask for: the metadata, plus the media sources and their streams, so cards can
/// show resolution and HDR (MediaItem.versions). Heavier than metadata alone, but a shelf or page
/// of items is still one request.
let listFields = [
    "SortName", "Overview", "OriginalTitle", "Taglines", "Genres", "MediaSources", "MediaStreams",
    "ProviderIds",
]

extension MediaSourceInfo {
    /// One media source → `MediaVersion`. Track ids are Jellyfin stream indexes (what playback's
    /// `AudioStreamIndex` / `SubtitleStreamIndex` take); the version id is the media source id.
    func toMediaVersion(baseUrl: String, itemId: String) -> MediaVersion {
        let streams = mediaStreams ?? []
        let video = streams.first { $0.type == "Video" }?.toVideoTrack()
        return MediaVersion(
            id: id ?? "",
            name: name.flatMap(nonBlank) ?? video?.describe() ?? "Version",
            container: container,
            bitrateBps: bitrate,
            video: video,
            audio: streams.filter { $0.type == "Audio" }.map { $0.toAudioTrack() },
            subtitles: streams.filter { $0.type == "Subtitle" }
                .map {
                    $0.toSubtitleTrack(baseUrl: baseUrl, itemId: itemId, mediaSourceId: id ?? "")
                },
        )
    }
}

extension MediaStream {
    fileprivate func toVideoTrack() -> VideoTrack {
        // Jellyfin's VideoRangeType names the layer and its fallback together (e.g. DOVIWithHDR10 =
        // a Dolby Vision layer over an HDR10 base, profile 8.1).
        let (range, dolbyVision): (DynamicRange, DolbyVision?) =
            switch videoRangeType {
                case "HDR10": (.hdr10, nil)
                case "HDR10Plus": (.hdr10Plus, nil)
                case "HLG": (.hlg, nil)
                case "DOVI": (.dolbyVision, dolby(fallback: nil))
                case "DOVIWithHDR10": (.dolbyVision, dolby(fallback: .hdr10))
                case "DOVIWithHDR10Plus": (.dolbyVision, dolby(fallback: .hdr10Plus))
                case "DOVIWithHLG": (.dolbyVision, dolby(fallback: .hlg))
                case "DOVIWithSDR": (.dolbyVision, dolby(fallback: .sdr))
                case "DOVIWithEL": (.dolbyVision, dolby(fallback: .hdr10, enhancementLayer: true))
                case "DOVIWithELHDR10Plus":
                    (.dolbyVision, dolby(fallback: .hdr10Plus, enhancementLayer: true))
                // Dolby Vision metadata Jellyfin couldn't use: the profile says what's there, no
                // known fallback.
                case "DOVIInvalid": (.dolbyVision, dolby(fallback: nil))
                default: (.sdr, nil)
            }
        return VideoTrack(
            id: String(index ?? 0),
            codec: codec,
            width: width,
            height: height,
            range: range,
            dolbyVision: dolbyVision,
            profile: profile,
            bitDepth: bitDepth,
            frameRate: realFrameRate,
        )
    }

    private func dolby(fallback: DynamicRange?, enhancementLayer: Bool = false) -> DolbyVision {
        DolbyVision(
            profile: dvProfile,
            level: dvLevel,
            fallback: fallback,
            hasEnhancementLayer: enhancementLayer,
        )
    }

    fileprivate func toAudioTrack() -> AudioTrack {
        let spatial: SpatialAudio? =
            switch audioSpatialFormat {
                case "DolbyAtmos": .dolbyAtmos
                case "DTSX": .dtsX
                default: nil
            }
        return AudioTrack(
            id: String(index ?? 0),
            language: language,
            title: title.flatMap(nonBlank) ?? displayTitle,
            codec: codec,
            channels: channels,
            layout: channelLayout,
            spatial: spatial,
            isDefault: isDefault ?? false,
        )
    }

    fileprivate func toSubtitleTrack(baseUrl: String, itemId: String, mediaSourceId: String)
        -> SubtitleTrack
    {
        SubtitleTrack(
            id: String(index ?? 0),
            language: language,
            title: title.flatMap(nonBlank) ?? displayTitle,
            codec: codec,
            isDefault: isDefault ?? false,
            isForced: isForced ?? false,
            isExternal: isExternal ?? false,
            url: sidecarUrl(baseUrl: baseUrl, itemId: itemId, mediaSourceId: mediaSourceId),
            picturesUrl: picturesUrl(
                baseUrl: baseUrl,
                itemId: itemId,
                mediaSourceId: mediaSourceId,
            ),
        )
    }

    /// Where a separate text subtitle file is fetched from (nil for one inside the video, or an
    /// image one). Built here: the server only fills `DeliveryUrl` in its PlaybackInfo answer, and
    /// the tracks come from the item's details. Jellyfin converts to the format asked for: ASS
    /// stays ASS (to keep its styling), the rest come as WebVTT. No token in it: the player sends
    /// the stream's Authorization header with every request.
    private func sidecarUrl(baseUrl: String, itemId: String, mediaSourceId: String) -> String? {
        let textCodec = codec?.lowercased()
        guard isExternal == true, let textCodec, SubtitleTrack.textCodecs.contains(textCodec),
            nonBlank(mediaSourceId) != nil
        else { return nil }
        let format = textCodec == "ass" || textCodec == "ssa" ? "ass" : "vtt"
        return subtitleUrl(
            baseUrl: baseUrl,
            itemId: itemId,
            mediaSourceId: mediaSourceId,
            format: format,
        )
    }

    /// A PGS track, from inside the video or from its own file, which Jellyfin 10.9 on sends as it
    /// is. Only under its own name for the format: asked for as `sup`, the server tries to convert
    /// it and fails.
    private func picturesUrl(baseUrl: String, itemId: String, mediaSourceId: String) -> String? {
        guard codec?.lowercased() == "pgssub", nonBlank(mediaSourceId) != nil else { return nil }
        return subtitleUrl(
            baseUrl: baseUrl,
            itemId: itemId,
            mediaSourceId: mediaSourceId,
            format: "pgssub",
        )
    }

    private func subtitleUrl(
        baseUrl: String,
        itemId: String,
        mediaSourceId: String,
        format: String,
    ) -> String {
        var base = baseUrl
        while base.hasSuffix("/") { base.removeLast() }
        return
            "\(base)/Videos/\(itemId)/\(mediaSourceId)/Subtitles/\(index ?? 0)/0/Stream.\(format)"
    }
}
