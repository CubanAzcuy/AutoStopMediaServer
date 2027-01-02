import CoreBasics
import SdkApi

/// ISO 639-2/B, the "bibliographic" codes files often carry ("fre", "ger"): the system only names
/// the other forms, so each maps to its ISO 639-1 code.
private let bibliographicCodes = [
    "alb": "sq", "arm": "hy", "baq": "eu", "bur": "my", "chi": "zh",
    "cze": "cs", "dut": "nl", "fre": "fr", "geo": "ka", "ger": "de",
    "gre": "el", "ice": "is", "mac": "mk", "mao": "mi", "may": "ms",
    "per": "fa", "rum": "ro", "slo": "sk", "tib": "bo", "wel": "cy",
]

/// The `PlaybackChoices` for a title, for a presenter to put in its state: every version, and the
/// picked version's audio tracks and subtitles (plus "Off"), with `versionId` / `audioId` /
/// `subtitleId` marked (nil subtitle = off). Version is left out with no versions, Audio with no
/// audio tracks.
public func playbackChoicesOf(
    versions: [MediaVersion],
    versionId: String?,
    audioId: String?,
    subtitleId: String?,
    locale: Locale = .current,
) -> PlaybackChoices {
    var choices = PlaybackChoices()
    let version = versions.first { $0.id == versionId }
    if !versions.isEmpty {
        choices.version = PlaybackChoice(
            options: versions.map { versionOption($0) },
            selectedId: versionId,
        )
    }
    let audio = version?.audio ?? []
    if !audio.isEmpty {
        choices.audio = PlaybackChoice(
            options: audio.enumerated().map { audioOption($1, index: $0, locale: locale) },
            selectedId: audioId,
        )
    }
    if let version {
        let off = PlaybackOption(id: nil, label: "Off")
        let subtitles = version.subtitles.enumerated()
            .map { subtitleOption($1, index: $0, locale: locale) }
        choices.subtitles = PlaybackChoice(options: [off] + subtitles, selectedId: subtitleId)
    }
    return choices
}

// Each option's `detail` only adds what its `short` doesn't say.

/// Short "4K Dolby Vision P8 (HEVC)", detail "MKV · 62 Mbps" (and the server's name, if different).
private func versionOption(_ version: MediaVersion) -> PlaybackOption {
    let detail = [
        version.name != version.video?.describe() ? version.name : nil,
        version.container?.uppercased(),
        version.bitrateBps.flatMap { $0 > 0 ? "\(($0 + 500_000) / 1_000_000) Mbps" : nil },
    ]
    .compactMap { $0 }.joined(separator: " · ")
    let short = version.video.map { video in
        video.describe() + (video.codec.map { " (\(videoCodecName($0)))" } ?? "")
    }
    return PlaybackOption(
        id: version.id,
        label: version.name,
        detail: detail.isEmpty ? nil : detail,
        short: short ?? version.name,
    )
}

/// Short "English (TrueHD 7.1 Atmos)", detail "Commentary · Default".
private func audioOption(_ track: AudioTrack, index: Int, locale: Locale) -> PlaybackOption {
    let language = languageName(track.language, locale: locale)
    let name = language ?? track.title ?? "Track \(index + 1)"
    let spatial: String? =
        switch track.spatial {
            case .dolbyAtmos: "Atmos"
            case .dtsX: "DTS:X"
            case nil: nil
        }
    let sound = [
        track.codec.map(shortAudioCodecName),
        track.layout.map(layoutName) ?? track.channels.flatMap(channelsName),
        spatial,
    ]
    .compactMap { $0 }.joined(separator: " ")
    let detail = [ownTitle(track.title, language: language), track.isDefault ? "Default" : nil]
        .compactMap { $0 }.joined(separator: " · ")
    return PlaybackOption(
        id: track.id,
        label: name,
        detail: detail.isEmpty ? nil : detail,
        short: name + (sound.isEmpty ? "" : " (\(sound))"),
    )
}

/// Short "English Forced (PGS)", detail "SDH · External".
private func subtitleOption(_ track: SubtitleTrack, index: Int, locale: Locale) -> PlaybackOption {
    let language = languageName(track.language, locale: locale)
    let name = language ?? track.title ?? "Subtitles \(index + 1)"
    let detail = [ownTitle(track.title, language: language), track.isExternal ? "External" : nil]
        .compactMap { $0 }.joined(separator: " · ")
    return PlaybackOption(
        id: track.id,
        label: name,
        detail: detail.isEmpty ? nil : detail,
        short: name + (track.isForced ? " Forced" : "")
            + (track.codec.map { " (\(subtitleCodecName($0)))" } ?? ""),
    )
}

/// The track's own name, when it says more than its language. Jellyfin's made-up titles ("English -
/// Dolby TrueHD 7.1 - Default") repeat what the detail already says.
private func ownTitle(_ title: String?, language: String?) -> String? {
    guard let title, language != nil, !title.trimmingCharacters(in: .whitespaces).isEmpty,
        !title.contains(" - ")
    else { return nil }
    return title
}

/// A language's name in the device's language, from an ISO 639 code ("eng" → "English"). Nil for no
/// code, "und" (undetermined), or one the system doesn't know.
public func languageName(_ code: String?, locale: Locale = .current) -> String? {
    guard let code, !code.trimmingCharacters(in: .whitespaces).isEmpty, code.lowercased() != "und"
    else { return nil }
    let tag = bibliographicCodes[code.lowercased()] ?? code
    guard let name = locale.localizedString(forLanguageCode: tag), !name.isEmpty,
        name.lowercased() != tag.lowercased()
    else { return nil }
    return name.prefix(1).uppercased() + name.dropFirst()
}

private func videoCodecName(_ codec: String) -> String {
    switch codec.lowercased() {
        case "hevc", "h265": "HEVC"
        case "h264", "avc": "H.264"
        case "av1": "AV1"
        case "vp9": "VP9"
        case "mpeg2video": "MPEG-2"
        case "vc1": "VC-1"
        default: codec.uppercased()
    }
}

// swiftlint:disable:next cyclomatic_complexity - a table: one row a case
private func audioCodecName(_ codec: String) -> String {
    switch codec.lowercased() {
        case "truehd": "Dolby TrueHD"
        case "eac3": "Dolby Digital+"
        case "ac3": "Dolby Digital"
        case "dts", "dca": "DTS"
        case "dts-hd ma", "dtshd", "dts-hd": "DTS-HD MA"
        case "aac": "AAC"
        case "flac": "FLAC"
        case "opus": "Opus"
        case "mp3": "MP3"
        case "pcm", "lpcm": "PCM"
        default: codec.lowercased().hasPrefix("pcm") ? "PCM" : codec.uppercased()
    }
}

/// The chip form: "TrueHD", "DD+", "DTS-HD MA"…
private func shortAudioCodecName(_ codec: String) -> String {
    switch codec.lowercased() {
        case "truehd": "TrueHD"
        case "eac3": "DD+"
        case "ac3": "DD"
        default: audioCodecName(codec)
    }
}

private func subtitleCodecName(_ codec: String) -> String {
    switch codec.lowercased() {
        case "subrip", "srt": "SRT"
        case "ass", "ssa": "ASS"
        case "pgssub", "pgs", "hdmv_pgs_subtitle": "PGS"
        case "dvdsub", "dvd_subtitle", "vobsub": "VobSub"
        case "webvtt", "vtt": "WebVTT"
        case "mov_text", "tx3g": "Text"
        default: codec.uppercased()
    }
}

/// "5.1(side)" → "5.1", "stereo" → "Stereo".
private func layoutName(_ layout: String) -> String {
    let name = String(layout.prefix { $0 != "(" }).trimmingCharacters(in: .whitespaces)
    return name.prefix(1).uppercased() + name.dropFirst()
}

private func channelsName(_ channels: Int) -> String? {
    switch channels {
        case 1: "Mono"
        case 2: "Stereo"
        case 6: "5.1"
        case 8: "7.1"
        default: channels > 0 ? "\(channels) ch" : nil
    }
}
