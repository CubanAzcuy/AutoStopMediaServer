/// What an Android device says of itself, as `MediaCodecList`, the screen and the sound outputs do:
/// MIME types, and the profile and level numbers of `MediaCodecInfo.CodecProfileLevel`. The app
/// fills it from the video library's `DeviceMedia`.
public struct DeviceFormats: Equatable, Sendable {
    public struct Decoder: Equatable, Sendable {
        // swiftlint:disable:next nesting - the name the server gives it
        public struct ProfileLevel: Equatable, Sendable {
            public var profile: Int
            public var level: Int

            public init(profile: Int, level: Int) {
                self.profile = profile
                self.level = level
            }
        }

        public var mimeType: String
        /// Software decoders stutter with large videos on a TV box.
        public var isHardware: Bool
        /// 0 when it doesn't say (sound).
        public var maxWidth: Int
        public var maxHeight: Int
        public var profiles: [ProfileLevel]

        public init(
            mimeType: String,
            isHardware: Bool = true,
            maxWidth: Int = 0,
            maxHeight: Int = 0,
            profiles: [ProfileLevel] = [],
        ) {
            self.mimeType = mimeType
            self.isHardware = isHardware
            self.maxWidth = maxWidth
            self.maxHeight = maxHeight
            self.profiles = profiles
        }
    }

    public var decoders: [Decoder]
    /// Sound the HDMI output takes undecoded, as MIME types; empty while headphones or Bluetooth
    /// have the sound.
    public var passThrough: Set<String>
    /// What the screen shows now.
    public var hdrTypes: Set<JellyfinHdrType>

    public init(
        decoders: [Decoder],
        passThrough: Set<String> = [],
        hdrTypes: Set<JellyfinHdrType> = [],
    ) {
        self.decoders = decoders
        self.passThrough = passThrough
        self.hdrTypes = hdrTypes
    }
}

/// Video that's only direct played with a hardware decoder: in software it stutters on a TV box.
private let hardwareOnlyCodecs: Set<String> = ["hevc", "av1", "vp9"]

private let dolbyVisionMime = "video/dolby-vision"

private let videoCodecs = [
    "video/avc": "h264", "video/hevc": "hevc", "video/av01": "av1", "video/x-vnd.on2.vp9": "vp9",
    "video/mpeg2": "mpeg2video",
    "video/mp4v-es": "mpeg4", "video/wvc1": "vc1", "video/vc1": "vc1",
]

private let audioCodecNames = [
    "audio/mp4a-latm": "aac", "audio/mpeg": "mp3", "audio/mpeg-l2": "mp2", "audio/ac3": "ac3",
    "audio/eac3": "eac3", "audio/flac": "flac",
    "audio/opus": "opus", "audio/vorbis": "vorbis", "audio/true-hd": "truehd",
    "audio/vnd.dts": "dts", "audio/vnd.dts.hd": "dts",
]

/// The surround formats a TV or receiver takes as they are, in the order the profile lists them.
private let passThroughCodecNames = [
    ("audio/ac3", "ac3"), ("audio/eac3", "eac3"), ("audio/vnd.dts", "dts"),
    ("audio/vnd.dts.hd", "dts"), ("audio/true-hd", "truehd"),
]

extension JellyfinCapabilities {
    /// As the Kotlin app reads a box (`JellyfinDeviceProfile.kt`): per video codec the most capable
    /// decoder, HEVC, AV1 and VP9 only in hardware.
    public init(_ formats: DeviceFormats) {
        var video: [(codec: String, decoder: DeviceFormats.Decoder)] = []
        var audio: [String] = []
        var dolbyVision = false
        for decoder in formats.decoders {
            let mimeType = decoder.mimeType.lowercased()
            if let sound = audioCodecNames[mimeType], !audio.contains(sound) { audio.append(sound) }
            if mimeType == dolbyVisionMime { dolbyVision = true }
            guard let codec = videoCodecs[mimeType] else { continue }
            if hardwareOnlyCodecs.contains(codec) && !decoder.isHardware { continue }
            if let place = video.firstIndex(where: { $0.codec == codec }) {
                if isBetter(decoder, than: video[place].decoder) { video[place].decoder = decoder }
            } else {
                video.append((codec, decoder))
            }
        }
        var passed: [String] = []
        for (mimeType, codec) in passThroughCodecNames
        where formats.passThrough.contains(mimeType) && !passed.contains(codec) {
            passed.append(codec)
        }
        self.init(
            videoDecoders: video.map { jellyfinDecoder($0.codec, $0.decoder) },
            audioCodecs: audio,
            passthroughCodecs: passed,
            hdrTypes: formats.hdrTypes,
            dolbyVisionDecoder: dolbyVision,
        )
    }
}

/// Hardware beats software, then the bigger height wins.
private func isBetter(_ decoder: DeviceFormats.Decoder, than other: DeviceFormats.Decoder) -> Bool {
    if decoder.isHardware != other.isHardware { return decoder.isHardware }
    return decoder.maxHeight > other.maxHeight
}

private func jellyfinDecoder(_ codec: String, _ decoder: DeviceFormats.Decoder)
    -> JellyfinVideoDecoder
{
    var profiles: [String] = []
    for name in decoder.profiles.compactMap({ jellyfinProfile(codec, $0.profile) })
    where !profiles.contains(name) { profiles.append(name) }
    // Android's level constants grow with the level, so the largest is the highest supported.
    let level = decoder.profiles.map(\.level).max().flatMap { jellyfinLevel(codec, $0) }
    return JellyfinVideoDecoder(
        codec: codec,
        maxWidth: decoder.maxWidth > 0 ? decoder.maxWidth : nil,
        maxHeight: decoder.maxHeight > 0 ? decoder.maxHeight : nil,
        profiles: profiles,
        maxLevel: level,
    )
}

/// Jellyfin's name for an Android codec profile (the numbers are
/// `MediaCodecInfo.CodecProfileLevel`'s).
private func jellyfinProfile(_ codec: String, _ profile: Int) -> String? {
    switch codec {
        case "h264": h264Profile(profile)
        case "hevc": hevcProfile(profile)
        case "vp9": vp9Profile(profile)
        case "av1": [0x01, 0x02, 0x1000, 0x2000].contains(profile) ? "main" : nil
        default: nil
    }
}

private func h264Profile(_ profile: Int) -> String? {
    switch profile {
        case 0x01, 0x10000: "baseline"
        case 0x02: "main"
        case 0x04: "extended"
        case 0x08, 0x80000: "high"
        case 0x10: "high 10"
        case 0x20: "high 4:2:2"
        case 0x40: "high 4:4:4"
        default: nil
    }
}

private func hevcProfile(_ profile: Int) -> String? {
    switch profile {
        case 0x01: "main"
        case 0x02, 0x1000, 0x2000: "main 10"
        case 0x04: "main still picture"
        default: nil
    }
}

private func vp9Profile(_ profile: Int) -> String? {
    switch profile {
        case 0x01: "profile 0"
        case 0x02: "profile 1"
        case 0x04, 0x1000, 0x4000: "profile 2"
        case 0x08, 0x2000, 0x8000: "profile 3"
        default: nil
    }
}

/// H.264's levels as Jellyfin numbers them, by the bit of Android's constant: 1, 1b, 1.1 … 6.2.
private let h264Levels = [
    10, 11, 11, 12, 13, 20, 21, 22, 30, 31, 32, 40, 41, 42, 50, 51, 52, 60, 61, 62,
]
/// HEVC's, level × 30; Android has two bits for each (main and high tier).
private let hevcLevels = [30, 60, 63, 90, 93, 120, 123, 150, 153, 156, 180, 183, 186]

/// Jellyfin's number for an Android codec level: H.264 "4.1" is 41, HEVC 5.1 is 153.
private func jellyfinLevel(_ codec: String, _ level: Int) -> Int? {
    guard level > 0, level & (level - 1) == 0 else { return nil }
    let bit = level.trailingZeroBitCount
    switch codec {
        case "h264": return h264Levels.indices.contains(bit) ? h264Levels[bit] : nil
        case "hevc": return hevcLevels.indices.contains(bit / 2) ? hevcLevels[bit / 2] : nil
        default: return nil
    }
}
