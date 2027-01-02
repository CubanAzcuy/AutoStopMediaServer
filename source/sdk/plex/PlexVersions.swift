import SdkApi

private let video = 1

private let audio = 2

private let subtitle = 3

/// One Plex Media (a file / edition) → `MediaVersion`. The version id is the media id; track ids
/// are Plex stream ids (what playback's audioStreamID / subtitleStreamID take). A multi-part file
/// (CD1, CD2) plays its first part only, so its tracks are that part's. `fileUrl` makes a stream's
/// key (a separate subtitle file's download path) into a full URL.
extension PlexMedia {
    func toMediaVersion(fileUrl: (String) -> String?) -> MediaVersion {
        let streams = part.first?.stream ?? []
        // Lists (on deck, recently added, a library page) send each Media without its streams: then
        // the video is made from the Media's own size, so resolution still shows (HDR needs
        // streams, so it reads as SDR until `details`).
        let videoTrack =
            streams.first { $0.streamType == video }?.toVideoTrack(self) ?? sizeOnlyVideo()
        return MediaVersion(
            id: String(id),
            name: videoTrack?.describe() ?? videoResolution ?? "Version",
            container: container,
            // Plex gives kbps.
            bitrateBps: bitrate.map { $0 * 1000 },
            video: videoTrack,
            audio: streams.filter { $0.streamType == audio }.map { $0.toAudioTrack() },
            subtitles: streams.filter { $0.streamType == subtitle }
                .map { $0.toSubtitleTrack(fileUrl: fileUrl) },
        )
    }

    /// A video track from the Media alone (no stream): its size, or its resolution label ("4k",
    /// "1080").
    private func sizeOnlyVideo() -> VideoTrack? {
        var resolution = Resolution.from(width: width, height: height)
        if resolution == .unknown {
            switch videoResolution?.lowercased() {
                case "4k": resolution = .uhd4K
                case "1080": resolution = .fhd1080p
                case "720": resolution = .hd720p
                case "480", "576", "sd": resolution = .sd
                default: return nil
            }
        }
        return VideoTrack(id: "", width: width, height: height, resolution: resolution)
    }
}

extension PlexStream {
    fileprivate func toVideoTrack(_ media: PlexMedia) -> VideoTrack {
        let trackWidth = width ?? media.width
        let trackHeight = height ?? media.height
        // HDR10+ has no field of its own; Plex names it in the stream's title.
        let names = [displayTitle, extendedDisplayTitle].compactMap { $0 }.joined(separator: " ")
            .lowercased()
        let base: DynamicRange =
            switch colorTrc {
                case "arib-std-b67": .hlg
                case "smpte2084": names.contains("hdr10+") ? .hdr10Plus : .hdr10
                default: .sdr
            }
        var dolbyVision: DolbyVision?
        if doviPresent {
            // The base layer a screen without Dolby Vision shows.
            let fallback: DynamicRange? =
                switch doviBlCompatId {
                    case 1, 6: base == .hdr10Plus ? .hdr10Plus : .hdr10
                    case 2: .sdr
                    case 4: .hlg
                    default: nil
                }
            dolbyVision = DolbyVision(
                profile: doviProfile,
                level: doviLevel,
                fallback: fallback,
                hasEnhancementLayer: doviElPresent,
            )
        }
        return VideoTrack(
            id: String(id),
            codec: codec,
            width: trackWidth,
            height: trackHeight,
            resolution: Resolution.from(width: trackWidth, height: trackHeight),
            range: dolbyVision != nil ? .dolbyVision : base,
            dolbyVision: dolbyVision,
        )
    }

    fileprivate func toAudioTrack() -> AudioTrack {
        let names = [displayTitle, extendedDisplayTitle, title].compactMap { $0 }
            .joined(separator: " ").lowercased()
        // Plex has no field for these; it names them in the stream's title.
        var spatial: SpatialAudio?
        if names.contains("atmos") {
            spatial = .dolbyAtmos
        } else if names.contains("dts:x") || names.contains("dts-x") {
            spatial = .dtsX
        }
        return AudioTrack(
            id: String(id),
            language: languageCode ?? language,
            title: title.nonBlank ?? extendedDisplayTitle ?? displayTitle,
            codec: codec,
            channels: channels,
            layout: audioChannelLayout.map { String($0.prefix { $0 != "(" }) },
            spatial: spatial,
            isDefault: `default`,
        )
    }

    fileprivate func toSubtitleTrack(fileUrl: (String) -> String?) -> SubtitleTrack {
        let isText = codec.map { SubtitleTrack.textCodecs.contains($0.lowercased()) } ?? false
        return SubtitleTrack(
            id: String(id),
            language: languageCode ?? language,
            title: title.nonBlank ?? extendedDisplayTitle ?? displayTitle,
            codec: codec,
            isDefault: `default`,
            isForced: forced,
            isExternal: key != nil,
            // Plex sends the file as it is. No token in the URL: it goes as a header.
            url: isText ? key.flatMap(fileUrl) : nil,
        )
    }
}
