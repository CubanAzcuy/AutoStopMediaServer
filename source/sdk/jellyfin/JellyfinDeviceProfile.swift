/// 120 Mbps: enough for 4K remuxes on the local network.
private let maxBitrate = 120_000_000

/// A container no file is in.
private let noContainer = "none"

/// Uncompressed sound, which the player plays with no decoder.
private let pcmCodecs = ["pcm_s16le", "pcm_s24le", "pcm_s32le", "pcm_s16be", "pcm_s24be", "pcm_f32le"]

/// Image subtitles stay in the video; the player draws PGS and DVD subtitles itself.
private let imageSubtitleFormats = ["pgssub", "dvdsub", "dvbsub"]

/// What this box can play, as a Jellyfin device profile: Jellyfin compares each file against it and says whether it can be played as it is
/// (direct play), only repackaged (direct stream), or must be transcoded, and gives the transcode's URL.
///
/// - Direct play: the containers the player reads, with the video codecs this box decodes and the audio it decodes or passes through to the TV /
///   receiver over HDMI (DTS, TrueHD…), and PCM.
/// - Video range: only the HDR kinds the screen shows (and what falls back to one of them).
/// - Codec limits: per video codec, the decoder's size, profiles and level, so a file beyond them (4K on a 1080p box, 10-bit on an 8-bit
///   decoder) isn't sent as it is. `maxBitrate` caps the whole stream.
/// - Transcoding: HLS in MPEG-TS, to HEVC if this box decodes it (keeps HDR), else H.264. Not fragmented MP4: Jellyfin's fMP4 segments can start
///   at a negative time (the AAC encoder's lead-in), which ExoPlayer refuses ("Top bit not zero").
/// - Subtitles: text as separate files or in the HLS manifest, image ones (PGS, DVD, DVB) left in the file where the player draws them.
///
/// `converting`: the profile to ask with when a stream didn't play: nothing is copied, everything is encoded anew.
func deviceProfile(_ capabilities: JellyfinCapabilities, converting: Bool = false) -> DeviceProfile {
    let video = capabilities.videoDecoders.map(\.codec)
    let audio = distinct(capabilities.audioCodecs + pcmCodecs + capabilities.passthroughCodecs)
    let dolbyVision = capabilities.dolbyVisionDecoder && capabilities.hdrTypes.contains(.dolbyVision)
    let ranges = videoRanges(capabilities.hdrTypes, dolbyVision: dolbyVision)
    let hevc = video.contains("hevc") && capabilities.takesHevcStreams ? ["hevc"] : []
    // AV1 and VP9 only travel in fragmented MP4.
    let others = capabilities.hlsContainer == "mp4" ? video.filter { $0 == "av1" || $0 == "vp9" } : []
    let transcodeVideo = converting ? ["h264"] : (capabilities.encodesH264First ? ["h264"] + hevc : hevc + ["h264"]) + others
    // A stream-only player: what it takes is copied, and what has to be encoded is made AAC (the first), which all of them play.
    let streamsOnly = capabilities.containers.isEmpty
    let carried = capabilities.hlsContainer == "mp4" ? ["aac", "mp3", "ac3", "eac3", "flac", "opus"] : ["aac", "mp3", "ac3", "eac3"]
    let transcodeAudio = converting ? ["aac"]
        : (streamsOnly ? carried : ["eac3", "ac3", "aac"]).filter { audio.contains($0) || $0 == "aac" }
    let textSubtitles = capabilities.textSubtitleFormats.flatMap { [SubtitleProfile(format: $0, method: "External"), SubtitleProfile(format: $0, method: "Embed")] }
    return DeviceProfile(
        name: "Hour Glass TV",
        maxStreamingBitrate: maxBitrate,
        maxStaticBitrate: maxBitrate,
        // Where no file is played, a container no file has: with no profile at all Jellyfin finds no reason against a file, and
        // the limits for encoding anew never apply. (An empty name would mean every container.)
        directPlayProfiles: [DirectPlayProfile(
            type: "Video", container: streamsOnly ? noContainer : capabilities.containers.joined(separator: ","),
            // Converting: no picture passes, which is what makes Jellyfin keep to the limits for encoding anew.
            videoCodec: converting ? noContainer : video.joined(separator: ","), audioCodec: audio.joined(separator: ","))],
        transcodingProfiles: [TranscodingProfile(type: "Video", context: "Streaming", streamingProtocol: "hls", container: capabilities.hlsContainer,
                                                 videoCodec: transcodeVideo.joined(separator: ","),
                                                 audioCodec: transcodeAudio.joined(separator: ","),
                                                 maxAudioChannels: String(capabilities.maxAudioChannels),
                                                 conditions: conditions(capabilities.reencodeLimit))],
        codecProfiles: converting ? []
            : capabilities.videoDecoders.map { codecProfile($0, ranges: ranges, interlaced: capabilities.playsInterlaced) },
        subtitleProfiles: textSubtitles + [SubtitleProfile(format: "vtt", method: "Hls")]
            + (capabilities.drawsPictureSubtitles ? imageSubtitleFormats.map { SubtitleProfile(format: $0, method: "Embed") } : []))
}

/// The video ranges to direct play on a screen showing `hdrTypes`, as Jellyfin names them. `dolbyVision`: the screen and a decoder both do it;
/// without that, Dolby Vision files with a base layer the screen shows still play as that (the player decodes the base layer), and the ones
/// without one don't.
func videoRanges(_ hdrTypes: Set<JellyfinHdrType>, dolbyVision: Bool) -> [String] {
    let hdr10 = hdrTypes.contains(.hdr10)
    let hlg = hdrTypes.contains(.hlg)
    let hdr10Plus = hdrTypes.contains(.hdr10Plus)
    var ranges = ["SDR", "DOVIWithSDR"]
    if hdr10 { ranges.append("HDR10") }
    if hlg { ranges.append("HLG") }
    if hdr10Plus { ranges.append("HDR10Plus") }
    if hdr10 || dolbyVision { ranges.append("DOVIWithHDR10") }
    if hlg || dolbyVision { ranges.append("DOVIWithHLG") }
    if hdr10Plus || dolbyVision { ranges.append("DOVIWithHDR10Plus") }
    if dolbyVision { ranges += ["DOVI", "DOVIWithEL", "DOVIWithELHDR10Plus"] }
    return ranges
}

/// The limits for one codec: the decoder's size, profiles and highest level; the screen's video `ranges`.
private func codecProfile(_ decoder: JellyfinVideoDecoder, ranges: [String], interlaced: Bool) -> CodecProfile {
    let width = decoder.maxWidth.map { [atMost("Width", $0)] } ?? []
    let height = decoder.maxHeight.map { [atMost("Height", $0)] } ?? []
    let profiles = distinct(decoder.profiles.flatMap(withConstrained))
    // Jellyfin takes the allowed values pipe-separated.
    let allowedProfiles = profiles.isEmpty ? [] : [ProfileCondition(condition: "EqualsAny", property: "VideoProfile",
                                                                    value: profiles.joined(separator: "|"))]
    let level = decoder.maxLevel.map { [atMost("VideoLevel", $0)] } ?? []
    let allowedRanges = ProfileCondition(condition: "EqualsAny", property: "VideoRangeType", value: ranges.joined(separator: "|"))
    let depth = decoder.maxBitDepth.map { [atMost("VideoBitDepth", $0)] } ?? []
    let progressive = interlaced ? [] : [ProfileCondition(condition: "NotEquals", property: "IsInterlaced", value: "true")]
    return CodecProfile(type: "Video", codec: decoder.codec,
                        conditions: width + height + allowedProfiles + level + depth + progressive + [allowedRanges])
}

/// A box that decodes baseline or high decodes the constrained kind of it, which Jellyfin names apart.
private func withConstrained(_ profile: String) -> [String] {
    switch profile {
    case "baseline", "high": [profile, "constrained \(profile)"]
    default: [profile]
    }
}

private func conditions(_ limit: JellyfinReencodeLimit?) -> [ProfileCondition] {
    limit.map { [atMost("Width", $0.width), atMost("Height", $0.height), atMost("VideoBitrate", $0.bitrate)] } ?? []
}

private func atMost(_ property: String, _ value: Int) -> ProfileCondition {
    ProfileCondition(condition: "LessThanEqual", property: property, value: String(value))
}

private func distinct(_ values: [String]) -> [String] {
    var seen = Set<String>()
    return values.filter { seen.insert($0).inserted }
}
