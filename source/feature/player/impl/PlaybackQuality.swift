import DataLibraryApi
import FeaturePlayerApi
import SdkApi

/// The quality picked in the player's menu.
public enum QualityWish: String, CaseIterable, Sendable {
    case auto, original
    case p1080 = "1080p"
    case p720 = "720p"
    case p480 = "480p"

    public var label: String {
        switch self {
            case .auto: "Auto"
            case .original: "Original"
            default: rawValue
        }
    }
}

/// The ways there are to stream, best first: the film's own picture, or converted at 8, 4 or 2
/// Mbps.
enum Rung: Int, CaseIterable, Comparable {
    case original, p1080, p720, p480

    static func < (first: Rung, second: Rung) -> Bool { first.rawValue < second.rawValue }

    var bitrate: Int {
        switch self {
            case .original: 0
            case .p1080: 8_000_000
            case .p720: 4_000_000
            case .p480: 2_000_000
        }
    }
}

/// What the choice is made from.
struct Situation {
    var wish = QualityWish.auto
    /// Nil: nothing plays yet.
    var playing: Rung?
    var offered: Set<Rung>
    /// The film's own bitrate; nil: unknown.
    var filmBitrate: Int?
    var trouble: StreamTrouble?
    /// What plays is the server converting the film at its own size (counted as 1080p, the first
    /// smaller rung being 1080p itself).
    var fullSizeConversion = false
    /// Auto has already stepped down once for the server.
    var steppedForServer = false
    /// The best rung auto played before it stepped down for the network: as high as it goes back up
    /// by itself. Nil: it didn't.
    var networkCeiling: Rung?
    /// Bits a second the network has carried lately with nothing stalling (the player says so only
    /// then); nil: not said.
    var roomBps: Int?

    /// The first rung from `rung` down that there is.
    func first(from rung: Rung) -> Rung? {
        Rung.allCases.first { $0 >= rung && offered.contains($0) }
    }
}

/// What to stream; nil: stay as it is.
///
/// Auto takes the server's order and chooses nothing in front of it: the file as it is, else
/// repackaged, else converted, asked for at no more than the network carries. It steps down only
/// when the player says it keeps stalling (see `repeatedStalls` in video.js), one rung: for the
/// network, only to less than the film itself; for the server, only where it converts the picture,
/// since a smaller one is less work for it, from the film's own size to 1080p first, and once only.
/// After a step for the network it goes back up, one rung at a time and no higher than it was, when
/// the player says the network has long carried half as much again as the rung above needs with
/// nothing stalling.
func chooseQuality(_ s: Situation) -> Rung? {
    var choice: Rung?
    switch s.wish {
        case .original:
            choice = s.first(from: .original)
        case .p1080, .p720, .p480:
            choice = s.first(from: s.wish == .p1080 ? .p1080 : s.wish == .p720 ? .p720 : .p480)
        case .auto:
            guard let playing = s.playing else { return nil }
            switch s.trouble {
                case .network?: choice = lowerForNetwork(s, than: playing)
                case .server?: choice = smallerForServer(s, than: playing)
                case .frames?: return nil
                case nil: choice = backUp(s, from: playing)
            }
    }
    return choice == s.playing && !s.fullSizeConversion ? nil : choice
}

private func lowerForNetwork(_ s: Situation, than playing: Rung) -> Rung? {
    let film = s.filmBitrate ?? .max
    return Rung.allCases.first { $0 > playing && s.offered.contains($0) && $0.bitrate < film }
}

private func smallerForServer(_ s: Situation, than playing: Rung) -> Rung? {
    guard playing != .original, !s.steppedForServer else { return nil }
    let above = s.fullSizeConversion ? Rung.original : playing
    return Rung.allCases.first { $0 > above && s.offered.contains($0) }
}

/// One rung up, where the network has room for it.
private func backUp(_ s: Situation, from playing: Rung) -> Rung? {
    guard let ceiling = s.networkCeiling, let room = s.roomBps, playing > ceiling,
        let up = Rung.allCases.last(where: {
            $0 < playing && $0 >= ceiling && s.offered.contains($0)
        })
    else { return nil }
    let needs = up == .original ? s.filmBitrate ?? 0 : up.bitrate
    guard needs > 0, room >= needs + needs / 2 else { return nil }
    return up
}

/// Whether the server's stream at `url` carries the film's own picture, going by what its address
/// says.
func copiesPicture(_ url: String) -> Bool {
    let url = url.lowercased()
    if url.contains("allowvideostreamcopy=false") { return false }
    let reasons =
        url.split(whereSeparator: { $0 == "?" || $0 == "&" })
        .first { $0.hasPrefix("transcodereasons=") } ?? ""
    return !reasons.contains("video") && !reasons.contains("bitrate")
}

/// Where `stream` stands.
func rung(of stream: PlaybackStream) -> Rung? {
    switch stream.height {
        case 1080: .p1080
        case 720: .p720
        case 480: .p480
        default:
            stream.method == .directPlay || (!stream.converted && copiesPicture(stream.url))
                ? .original : .p1080
    }
}

/// The stream of a rung: the smaller ones by their size, so that the plain converted one is only
/// for when something fails. The film's own picture is the file only where the server puts it
/// first.
func index(of rung: Rung, in streams: [PlaybackStream]) -> Int? {
    if rung == .original && streams.first?.method == .directPlay { return 0 }
    return streams.firstIndex { stream in
        switch rung {
            case .original:
                stream.method != .directPlay && !stream.converted && copiesPicture(stream.url)
            case .p1080: stream.height == 1080
            case .p720: stream.height == 720
            case .p480: stream.height == 480
        }
    }
}

/// Whether there is anything to choose between: only the server of a web page offers smaller
/// streams.
func hasQualities(_ streams: [PlaybackStream]) -> Bool { streams.contains { $0.height != nil } }

/// How `stream` reaches the player, in a word: the file as it is, the film's picture in the
/// server's stream, or converted, and why. With the file's own `format` ("mkv, hevc, dts") after
/// it, and for a repackaged one what made the server do it.
func how(_ stream: PlaybackStream, format: String = "") -> String {
    let file = format.isEmpty ? "" : " (\(format))"
    if stream.method == .directPlay { return "Direct" + file }
    if !stream.converted && copiesPicture(stream.url) {
        let why = repackagingReasons(stream.url)
        return "Repackaged" + (why.isEmpty ? "" : " for " + why) + file
    }
    return "Converted (\(stream.quality ?? conversionReason(stream.url)))" + file
}

/// The file's container, picture and picked sound, as the server names them.
func fileFormat(_ version: MediaVersion?, audioId: String?) -> String {
    guard let version else { return "" }
    let audio = version.audio.first { $0.id == audioId } ?? version.defaultAudio()
    return [version.container, version.video?.codec, audio?.codec].compactMap { $0 }
        .joined(separator: ", ")
}

/// Why the server repackages a file it can copy the picture of, from the reasons in its address;
/// empty when it names none.
private func repackagingReasons(_ url: String) -> String {
    let words: [(reason: String, word: String)] = [
        ("containernotsupported", "the container"), ("audiocodecnotsupported", "the sound codec"),
        ("audiochannelsnotsupported", "the sound channels"),
        ("audioprofilenotsupported", "the sound profile"),
        ("audiosampleratenotsupported", "the sound rate"),
        ("secondaryaudionotsupported", "another sound track"),
        ("videocodectagnotsupported", "the picture's tag"),
        ("subtitlecodecnotsupported", "the subtitles"),
        ("directplayerror", "a failed direct play"),
    ]
    return named(transcodeReasons(url), by: words).joined(separator: " and ")
}

/// The server's reasons, each as it is written: `TranscodeReasons=A,B` in any case, its comma
/// written out or not.
private func transcodeReasons(_ url: String) -> [String] {
    let parts = url.lowercased().split(whereSeparator: { $0 == "?" || $0 == "&" })
    let list =
        parts.first { $0.hasPrefix("transcodereasons=") }?.dropFirst("transcodereasons=".count)
        ?? ""
    var reasons: [String] = []
    var current = ""
    var rest = Substring(list)
    while let first = rest.first {
        let comma = first == "," || rest.hasPrefix("%2c")
        if comma {
            if !current.isEmpty { reasons.append(current) }
            current = ""
            rest = rest.dropFirst(first == "," ? 1 : 3)
        } else {
            current.append(first)
            rest = rest.dropFirst()
        }
    }
    if !current.isEmpty { reasons.append(current) }
    return reasons
}

/// The words for `reasons` in the order of `words`, each reason matched whole.
private func named(_ reasons: [String], by words: [(reason: String, word: String)]) -> [String] {
    words.filter { reasons.contains($0.reason) }.map(\.word)
}

/// Why the server converts the picture, from the reasons it writes into its address: each one it
/// gives, so that a stats paste says which rule the file broke.
private func conversionReason(_ url: String) -> String {
    let reasons = transcodeReasons(url)
    let words: [(reason: String, word: String)] = [
        ("containerbitrateexceedslimit", "network too slow for it"),
        ("videocodecnotsupported", "video codec"),
        ("videocodectagnotsupported", "video codec tag"),
        ("videorangetypenotsupported", "HDR kind"),
        ("videoprofilenotsupported", "video profile"), ("videolevelnotsupported", "video level"),
        ("videobitdepthnotsupported", "bit depth"),
        ("videoresolutionnotsupported", "picture size"),
        ("videoframeratenotsupported", "frame rate"),
        ("refframesnotsupported", "reference frames"),
        ("subtitlecodecnotsupported", "subtitles"), ("interlacedvideonotsupported", "interlaced"),
        ("anamorphicvideonotsupported", "anamorphic"), ("videobitratenotsupported", "bitrate"),
    ]
    let found = named(reasons, by: words)
    if !found.isEmpty { return found.joined(separator: ", ") }
    // Asked again after it didn't play.
    if url.lowercased().contains("allowvideostreamcopy=false") { return "after an error" }
    return reasons.isEmpty ? "by the server" : reasons.joined(separator: ", ")
}

/// What is happening, for the menu (and for a picture of it sent to whoever looks into a stutter):
/// no address.
func statusLine(how: String, stats: StreamStats?) -> String {
    var parts = [how]
    if let stats {
        if stats.width > 0 { parts.append("\(stats.width)x\(stats.height)") }
        if stats.bitrate > 0 {
            parts.append("\(oneDecimal(Double(stats.bitrate) / 1_000_000)) Mbps")
        }
        if stats.speed > 0 { parts.append("server \(oneDecimal(stats.speed))x") }
        if let dropped = stats.droppedFrames {
            parts.append(
                stats.frames.map { "\(dropped) of \($0) frames dropped" }
                    ?? "\(dropped) frames dropped"
            )
        }
        if let loaded = stats.loadedSeconds { parts.append("\(Int(loaded)) s loaded") }
    }
    return parts.joined(separator: " · ")
}

private func oneDecimal(_ value: Double) -> String {
    let tenths = Int((value * 10).rounded())
    return "\(tenths / 10).\(tenths % 10)"
}
