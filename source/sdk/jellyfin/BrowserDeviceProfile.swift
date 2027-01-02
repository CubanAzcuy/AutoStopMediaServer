/// jellyfin-web's two limits (`getMaxBitrate` and `MaxStaticBitrate`).
private let streamingBitrate = 120_000_000
private let staticBitrate = 100_000_000

/// The device profile jellyfin-web 10.11.0 sends for a desktop or phone browser
/// (`browserDeviceProfile.js`), in its order.
///
/// Left out, and why:
/// - TVs, game consoles, Edge before Chromium, the native shells and their containers (ts, m2ts,
///   avi…): no page of ours runs there.
/// - Audio-only profiles: the app plays no music.
/// - The settings of jellyfin-web's own (DTS, TrueHD, Hi10p, channels, burn-in, fMP4 preference):
///   the app has none, so their defaults hold.
/// - ASS / SSA subtitles as files: the website draws them itself, we can't, so the server makes VTT
///   of them.
/// - DVD and DVB picture subtitles: the page draws PGS only, so the server puts these into the
///   video.
/// - iOS before 13 (its H.264 level in TS): no browser that runs the app is that old.
func browserProfile(_ browser: JellyfinBrowser) -> DeviceProfile {
    let abilities = BrowserAbilities(browser)
    var direct = fileProfiles(abilities)
    var transcoding: [TranscodingProfile] = []
    for stream in hlsStreams(abilities) {
        direct.append(directPlay("hls", video: stream.video, audio: stream.audio))
        transcoding.append(transcodingProfile(stream, abilities))
    }
    var codecProfiles = audioCodecProfiles(abilities)
    // Safari plays Opus in stereo only: the stream carries it only then.
    if abilities.safariOpus {
        let stereo = [condition("LessThanEqual", "AudioChannels", "2")]
        codecProfiles.append(CodecProfile(type: "VideoAudio", codec: "opus", conditions: stereo))
        let opusOnly = splitOpus(from: &transcoding, conditions: stereo)
        transcoding += opusOnly
    }
    codecProfiles += videoCodecProfiles(abilities)

    return DeviceProfile(
        name: "Hour Glass TV",
        maxStreamingBitrate: streamingBitrate,
        maxStaticBitrate: staticBitrate,
        directPlayProfiles: direct,
        transcodingProfiles: transcoding,
        codecProfiles: codecProfiles,
        subtitleProfiles: [
            SubtitleProfile(format: "vtt", method: "External"),
            SubtitleProfile(format: "pgssub", method: "External"),
        ],
        responseProfiles: [
            ResponseProfile(type: "Video", container: "m4v", mimeType: "video/mp4")
        ],
    )
}

/// What a file is played as it is in.
private func fileProfiles(_ abilities: BrowserAbilities) -> [DirectPlayProfile] {
    let kind = abilities.kind
    var direct: [DirectPlayProfile] = []
    if !abilities.webmVideo.isEmpty {
        direct.append(directPlay("webm", video: abilities.webmVideo, audio: abilities.webmAudio))
    }
    if !abilities.mp4Video.isEmpty {
        direct.append(directPlay("mp4,m4v", video: abilities.mp4Video, audio: abilities.fileAudio))
        if abilities.can(Question.mkv) || abilities.can(Question.mkvShort)
            || (kind.edge && kind.windows)
        {
            direct.append(directPlay("mkv", video: abilities.mp4Video, audio: abilities.fileAudio))
        }
    }
    if kind.safari || kind.chrome || kind.edge {
        direct.append(directPlay("mov", video: ["h264"], audio: abilities.fileAudio))
    }
    return direct
}

/// One HLS stream a browser can take: its container and codecs.
private struct HlsStream {
    let container: String
    let video: [String]
    let audio: [String]
}

private func hlsStreams(_ abilities: BrowserAbilities) -> [HlsStream] {
    let kind = abilities.kind
    // Fragmented MP4 first where it is sure to play (jellyfin-web's default for these browsers).
    var fragmented = kind.safari || kind.firefox || kind.chrome || kind.edge
    if kind.safari && !(kind.iOS && kind.version >= 11 || kind.mac) { fragmented = false }
    var streams = [
        HlsStream(container: "ts", video: abilities.tsVideo, audio: abilities.tsAudio)
    ]
    if fragmented {
        let first = HlsStream(
            container: "mp4",
            video: abilities.fragmentedVideo,
            audio: abilities.fragmentedAudio,
        )
        streams.insert(first, at: 0)
    }
    return streams.filter { !$0.video.isEmpty && !$0.audio.isEmpty }
}

private func transcodingProfile(_ stream: HlsStream, _ abilities: BrowserAbilities)
    -> TranscodingProfile
{
    let kind = abilities.kind
    let nativeHls = abilities.can(Question.hlsOld) || abilities.can(Question.hlsApple)
    return TranscodingProfile(
        type: "Video",
        context: "Streaming",
        streamingProtocol: "hls",
        container: stream.container,
        videoCodec: stream.video.joined(separator: ","),
        audioCodec: stream.audio.joined(separator: ","),
        maxAudioChannels: String(abilities.channels),
        minSegments: kind.iOS || kind.mac ? "2" : "1",
        breakOnNonKeyFrames: kind.iOS || kind.mac || !nativeHls,
    )
}

/// Takes Opus out of the streams that have it, and gives those streams again with Opus alone,
/// under `conditions`.
private func splitOpus(
    from transcoding: inout [TranscodingProfile],
    conditions: [ProfileCondition],
) -> [TranscodingProfile] {
    var opusOnly: [TranscodingProfile] = []
    for index in transcoding.indices {
        var codecs = transcoding[index].audioCodec.split(separator: ",").map(String.init)
        guard codecs.contains("opus") else { continue }
        var opus = transcoding[index]
        opus.audioCodec = "opus"
        opus.applyConditions = conditions
        opusOnly.append(opus)
        codecs.removeAll { $0 == "opus" }
        transcoding[index].audioCodec = codecs.joined(separator: ",")
    }
    return opusOnly
}

/// What the sound may be: AAC that isn't HE-AAC where that isn't played, and only a file's first
/// sound track. A browser picks among a file's tracks through `audioTracks`, which Chrome and
/// Firefox don't give and our player doesn't use.
private func audioCodecProfiles(_ abilities: BrowserAbilities) -> [CodecProfile] {
    let first = condition("Equals", "IsSecondaryAudio", "false")
    var aac: [ProfileCondition] = []
    // jellyfin-web says nothing about it being required, which the server takes for required.
    if !abilities.can(Question.heAac) {
        aac.append(condition("NotEquals", "AudioProfile", "HE-AAC", required: true))
    }
    aac.append(first)
    return [
        CodecProfile(type: "VideoAudio", codec: "aac", conditions: aac),
        CodecProfile(type: "VideoAudio", conditions: [first]),
    ]
}

private func videoCodecProfiles(_ abilities: BrowserAbilities) -> [CodecProfile] {
    let plain = showsHdr(abilities.kind) ? "SDR|HDR10|HLG" : "SDR"
    let ranges = dolbyRanges(abilities, plain: plain)
    var av1Level = 15
    for (level, types) in Question.av1Levels where types.allSatisfy(abilities.can) {
        av1Level = level
    }
    return [
        h264CodecProfile(abilities),
        hevcCodecProfile(abilities, ranges: ranges.hevc),
        CodecProfile(
            type: "Video",
            codec: "vp9",
            conditions: [condition("EqualsAny", "VideoRangeType", plain)],
        ),
        CodecProfile(
            type: "Video",
            codec: "av1",
            conditions: pictureLimits(profiles: "main", ranges: ranges.av1, level: av1Level),
        ),
    ]
}

/// Chrome on a computer, Edge from 121, Safari and Firefox on a Mac show HDR, on any screen: they
/// map it down themselves.
private func showsHdr(_ kind: BrowserKind) -> Bool {
    (kind.safari && (kind.mac || (kind.iOS && kind.version >= 11)))
        || (kind.edge && kind.version >= 121)
        || (kind.chrome && !kind.mobile)
        || (kind.firefox && kind.mac && !kind.iOS && kind.version >= 100)
}

/// `plain`, and for Safari, Dolby Vision's alone, what it says it shows of that.
private func dolbyRanges(_ abilities: BrowserAbilities, plain: String)
    -> (hevc: String, av1: String)
{
    let kind = abilities.kind
    var hevc = plain
    var av1 = plain
    if kind.safari && (kind.mac || (kind.iOS && kind.version >= 13)) {
        if abilities.can(Question.dolbyVision5) { hevc += "|DOVI" }
        if abilities.can(Question.dolbyVision8) {
            hevc += "|DOVIWithHDR10|DOVIWithHLG|DOVIWithSDR"
        }
        if abilities.can(Question.dolbyVisionAv1) {
            av1 += "|DOVI|DOVIWithHDR10|DOVIWithHLG|DOVIWithSDR"
        }
    }
    return (hevc, av1)
}

private func h264CodecProfile(_ abilities: BrowserAbilities) -> CodecProfile {
    let kind = abilities.kind
    var level = 42
    if abilities.can(Question.h264Level51) { level = 51 }
    if abilities.can(Question.h264Level52) { level = 52 }
    var profiles = "high|main|baseline|constrained baseline"
    if abilities.can(Question.h264High10) && !kind.safari && !kind.iOS && !kind.mobile {
        profiles += "|high 10"
    }
    let progressive = condition("NotEquals", "IsInterlaced", "true")
    return CodecProfile(
        type: "Video",
        codec: "h264",
        conditions: pictureLimits(profiles: profiles, ranges: "SDR", level: level) + [progressive],
    )
}

private func hevcCodecProfile(_ abilities: BrowserAbilities, ranges: String) -> CodecProfile {
    var level = 120
    var profiles = "main"
    if Question.hevcMain41.contains(where: abilities.can) { level = 123 }
    for (main10, types) in Question.hevcMain10Levels where types.contains(where: abilities.can) {
        level = main10
        profiles = "main|main 10"
    }
    let progressive = condition("NotEquals", "IsInterlaced", "true")
    var conditions =
        pictureLimits(profiles: profiles, ranges: ranges, level: level) + [progressive]
    if abilities.kind.safari {
        conditions.append(condition("EqualsAny", "VideoCodecTag", "hvc1|dvh1", required: true))
        conditions.append(condition("LessThanEqual", "VideoFramerate", "60", required: true))
    }
    return CodecProfile(type: "Video", codec: "hevc", conditions: conditions)
}

/// What the codecs with levels are held to.
private func pictureLimits(profiles: String, ranges: String, level: Int) -> [ProfileCondition] {
    [
        condition("NotEquals", "IsAnamorphic", "true"),
        condition("EqualsAny", "VideoProfile", profiles),
        condition("EqualsAny", "VideoRangeType", ranges),
        condition("LessThanEqual", "VideoLevel", String(level)),
    ]
}

private func directPlay(_ container: String, video: [String], audio: [String]) -> DirectPlayProfile
{
    DirectPlayProfile(
        type: "Video",
        container: container,
        videoCodec: video.joined(separator: ","),
        audioCodec: audio.joined(separator: ","),
    )
}

private func condition(
    _ condition: String,
    _ property: String,
    _ value: String,
    required: Bool = false,
) -> ProfileCondition {
    ProfileCondition(condition: condition, property: property, value: value, isRequired: required)
}
