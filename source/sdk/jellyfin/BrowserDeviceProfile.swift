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

    // Fragmented MP4 first where it is sure to play (jellyfin-web's default for these browsers).
    var fragmented = kind.safari || kind.firefox || kind.chrome || kind.edge
    let nativeHls = abilities.can(Question.hlsOld) || abilities.can(Question.hlsApple)
    if kind.safari && !(kind.iOS && kind.version >= 11 || kind.mac) { fragmented = false }
    var transcoding: [TranscodingProfile] = []
    var streams = [("ts", abilities.tsVideo, abilities.tsAudio)]
    if fragmented {
        streams.insert(("mp4", abilities.fragmentedVideo, abilities.fragmentedAudio), at: 0)
    }
    for (container, video, audio) in streams where !video.isEmpty && !audio.isEmpty {
        direct.append(directPlay("hls", video: video, audio: audio))
        transcoding.append(
            TranscodingProfile(
                type: "Video",
                context: "Streaming",
                streamingProtocol: "hls",
                container: container,
                videoCodec: video.joined(separator: ","),
                audioCodec: audio.joined(separator: ","),
                maxAudioChannels: String(abilities.channels),
                minSegments: kind.iOS || kind.mac ? "2" : "1",
                breakOnNonKeyFrames: kind.iOS || kind.mac || !nativeHls,
            )
        )
    }

    var codecProfiles = audioCodecProfiles(abilities)
    // Safari plays Opus in stereo only: the stream carries it only then.
    if abilities.safariOpus {
        let stereo = [condition("LessThanEqual", "AudioChannels", "2")]
        codecProfiles.append(CodecProfile(type: "VideoAudio", codec: "opus", conditions: stereo))
        var opusOnly: [TranscodingProfile] = []
        for index in transcoding.indices {
            var codecs = transcoding[index].audioCodec.split(separator: ",").map(String.init)
            guard codecs.contains("opus") else { continue }
            var opus = transcoding[index]
            opus.audioCodec = "opus"
            opus.applyConditions = stereo
            opusOnly.append(opus)
            codecs.removeAll { $0 == "opus" }
            transcoding[index].audioCodec = codecs.joined(separator: ",")
        }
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

/// The codec lists jellyfin-web builds from the answers.
private struct BrowserAbilities {
    var kind: BrowserKind
    var plays: Set<String>
    var channels = 2
    var safariOpus = false
    var fileAudio: [String] = []
    var webmAudio = ["vorbis"]
    var tsAudio: [String] = []
    var fragmentedAudio: [String] = []
    var mp4Video: [String] = []
    var webmVideo: [String] = []
    var tsVideo: [String] = []
    var fragmentedVideo: [String] = []

    var hevc: Bool { Question.hevc.contains(where: can) }
    var av1: Bool { Question.av1.allSatisfy(can) }

    init(_ browser: JellyfinBrowser) {
        kind = BrowserKind(userAgent: browser.userAgent, touchPoints: browser.touchPoints)
        plays = browser.plays
        channels = physicalChannels(browser.speakers)
        safariOpus = kind.safari && kind.version >= 17 && can(Question.opusInCaf)
        addAudio()
        addVideo()
    }

    func can(_ question: String) -> Bool { plays.contains(question) }

    private var ac3: Bool { can(Question.ac3) }
    private var eac3: Bool { can(Question.eac3) }

    private func physicalChannels(_ speakers: Int) -> Int {
        let surround = kind.safari || kind.chrome || kind.edge || kind.firefox
        if (ac3 || eac3) && surround { return max(speakers, 6) }
        if speakers > 2 { return surround ? speakers : 2 }
        if speakers > 0 { return speakers }
        return surround ? 6 : 2
    }

    private mutating func addAudio() {
        let mp3 = can(Question.mp3In4D) || can(Question.mp3In6B) || can(Question.mp3Named)
        // The first of the stream's codecs is what sound is converted to.
        if can(Question.aac) {
            fileAudio.append("aac")
            tsAudio.append("aac")
            fragmentedAudio.append("aac")
        }
        if mp3 { fileAudio.append("mp3") }
        if kind.safari || mp3 { tsAudio.append("mp3") }
        if can(Question.mp3InHlsOld) || can(Question.mp3InHlsApple) {
            fragmentedAudio.append("mp3")
        }
        if ac3 {
            let dolby = eac3 ? ["ac3", "eac3"] : ["ac3"]
            for codec in dolby {
                fileAudio.append(codec)
                if kind.edge { fragmentedAudio.append(codec) }
            }
            if can(Question.ac3InHlsOld) || can(Question.ac3InHlsApple) {
                tsAudio += dolby
                let missing = dolby.filter { !fragmentedAudio.contains($0) }
                fragmentedAudio += missing
            }
        }
        if mp3 && !kind.android
            && (kind.chrome || kind.edge || (kind.firefox && kind.version >= 83))
        {
            fileAudio.append("mp2")
            tsAudio.append("mp2")
            fragmentedAudio.append("mp2")
        }
        if can(Question.dtsMinus) || can(Question.dtsPlus) { fileAudio += ["dca", "dts"] }
        if can(Question.opus) || safariOpus {
            fileAudio.append("opus")
            webmAudio.append("opus")
            fragmentedAudio.append("opus")
        }
        if can(Question.flac) {
            fileAudio.append("flac")
            fragmentedAudio.append("flac")
        }
        if kind.iOS || (kind.mac && kind.safari) || can(Question.alac) {
            fileAudio.append("alac")
            fragmentedAudio.append("alac")
        }
    }

    private mutating func addVideo() {
        // WebM is unreliable on Safari 17 on.
        let webm = !kind.safari || (kind.version >= 15 && kind.version < 17)
        if av1
            && (kind.safari
                || (!kind.mobile && (kind.edge || kind.firefox || kind.chrome || kind.opera)))
        {
            fragmentedVideo.append("av1")
        }
        if hevc
            && (kind.edge || kind.safari || (kind.chrome && (!kind.android || kind.version >= 105))
                || (kind.opera && !kind.mobile) || (kind.firefox && kind.version >= 134))
        {
            fragmentedVideo.append("hevc")
        }
        if can(Question.h264) {
            mp4Video.append("h264")
            tsVideo.append("h264")
            fragmentedVideo.append("h264")
        }
        if hevc { mp4Video.append("hevc") }
        if can(Question.vc1) { mp4Video.append("vc1") }
        if can(Question.vp8) { webmVideo.append("vp8") }
        if can(Question.vp9) {
            if !kind.iOS && !(kind.firefox && kind.mac) { mp4Video.append("vp9") }
            if kind.safari || kind.edge || kind.chrome || kind.firefox {
                fragmentedVideo.append("vp9")
            }
            if webm { webmVideo.append("vp9") }
        }
        if av1 {
            mp4Video.append("av1")
            if webm { webmVideo.append("av1") }
        }
        if !kind.safari && can(Question.vp8) { fileAudio.append("vorbis") }
    }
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
    let kind = abilities.kind
    var h264Level = 42
    if abilities.can(Question.h264Level51) { h264Level = 51 }
    if abilities.can(Question.h264Level52) { h264Level = 52 }
    var h264Profiles = "high|main|baseline|constrained baseline"
    if abilities.can(Question.h264High10) && !kind.safari && !kind.iOS && !kind.mobile {
        h264Profiles += "|high 10"
    }

    var hevcLevel = 120
    var hevcProfiles = "main"
    if Question.hevcMain41.contains(where: abilities.can) { hevcLevel = 123 }
    for (level, types) in Question.hevcMain10Levels where types.contains(where: abilities.can) {
        hevcLevel = level
        hevcProfiles = "main|main 10"
    }
    var av1Level = 15
    for (level, types) in Question.av1Levels where types.allSatisfy(abilities.can) {
        av1Level = level
    }

    // Chrome on a computer, Edge from 121, Safari and Firefox on a Mac show HDR, on any screen:
    // they map it down themselves.
    let hdr =
        (kind.safari && (kind.mac || (kind.iOS && kind.version >= 11)))
        || (kind.edge && kind.version >= 121)
        || (kind.chrome && !kind.mobile)
        || (kind.firefox && kind.mac && !kind.iOS && kind.version >= 100)
    let plain = hdr ? "SDR|HDR10|HLG" : "SDR"
    var hevcRanges = plain
    var av1Ranges = plain
    // Dolby Vision is Safari's alone.
    if kind.safari && (kind.mac || (kind.iOS && kind.version >= 13)) {
        if abilities.can(Question.dolbyVision5) { hevcRanges += "|DOVI" }
        if abilities.can(Question.dolbyVision8) {
            hevcRanges += "|DOVIWithHDR10|DOVIWithHLG|DOVIWithSDR"
        }
        if abilities.can(Question.dolbyVisionAv1) {
            av1Ranges += "|DOVI|DOVIWithHDR10|DOVIWithHLG|DOVIWithSDR"
        }
    }

    let progressive = condition("NotEquals", "IsInterlaced", "true")
    var hevc =
        pictureLimits(profiles: hevcProfiles, ranges: hevcRanges, level: hevcLevel) + [progressive]
    if kind.safari {
        hevc.append(condition("EqualsAny", "VideoCodecTag", "hvc1|dvh1", required: true))
        hevc.append(condition("LessThanEqual", "VideoFramerate", "60", required: true))
    }
    return [
        CodecProfile(
            type: "Video",
            codec: "h264",
            conditions: pictureLimits(profiles: h264Profiles, ranges: "SDR", level: h264Level) + [
                progressive
            ],
        ),
        CodecProfile(type: "Video", codec: "hevc", conditions: hevc),
        CodecProfile(
            type: "Video",
            codec: "vp9",
            conditions: [condition("EqualsAny", "VideoRangeType", plain)],
        ),
        CodecProfile(
            type: "Video",
            codec: "av1",
            conditions: pictureLimits(profiles: "main", ranges: av1Ranges, level: av1Level),
        ),
    ]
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
