import FeaturePlayerApi
import SdkApi

/// The quality picked in the player's menu.
public enum QualityWish: String, CaseIterable, Sendable {
    case auto, original, p1080 = "1080p", p720 = "720p", p480 = "480p"

    public var label: String {
        switch self {
        case .auto: "Auto"
        case .original: "Original"
        default: rawValue
        }
    }
}

/// The ways there are to stream, best first: the film's own picture, or converted at 8, 4 or 2 Mbps.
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

    /// The first rung from `rung` down that there is.
    func first(from rung: Rung) -> Rung? { Rung.allCases.first { $0 >= rung && offered.contains($0) } }
}

/// What to stream; nil: stay as it is.
///
/// Auto takes the server's order and chooses nothing in front of it: the file as it is, else repackaged, else converted, asked
/// for at no more than the network carries. It steps down only when the player says the network keeps stalling (see
/// `repeatedStalls` in video.js), one rung, and only to less than the film itself. It never goes back up by itself.
func chooseQuality(_ s: Situation) -> Rung? {
    var choice: Rung?
    switch s.wish {
    case .original:
        choice = s.first(from: .original)
    case .p1080, .p720, .p480:
        choice = s.first(from: s.wish == .p1080 ? .p1080 : s.wish == .p720 ? .p720 : .p480)
    case .auto:
        guard let playing = s.playing, s.trouble == .network else { return nil }
        let film = s.filmBitrate ?? .max
        choice = Rung.allCases.first { $0 > playing && s.offered.contains($0) && $0.bitrate < film }
    }
    return choice == s.playing ? nil : choice
}

/// Whether the server's stream at `url` carries the film's own picture, going by what its address says.
func copiesPicture(_ url: String) -> Bool {
    let url = url.lowercased()
    if url.contains("allowvideostreamcopy=false") { return false }
    let reasons = url.split(whereSeparator: { $0 == "?" || $0 == "&" }).first { $0.hasPrefix("transcodereasons=") } ?? ""
    return !reasons.contains("video") && !reasons.contains("bitrate")
}

/// Where `stream` stands.
func rung(of stream: PlaybackStream) -> Rung? {
    switch stream.height {
    case 1080: .p1080
    case 720: .p720
    case 480: .p480
    default: stream.method == .directPlay || (!stream.converted && copiesPicture(stream.url)) ? .original : .p1080
    }
}

/// The stream of a rung: the smaller ones by their size, so that the plain converted one is only for when something fails. The
/// film's own picture is the file only where the server puts it first.
func index(of rung: Rung, in streams: [PlaybackStream]) -> Int? {
    if rung == .original && streams.first?.method == .directPlay { return 0 }
    return streams.firstIndex { stream in
        switch rung {
        case .original: stream.method != .directPlay && !stream.converted && copiesPicture(stream.url)
        case .p1080: stream.height == 1080
        case .p720: stream.height == 720
        case .p480: stream.height == 480
        }
    }
}

/// Whether there is anything to choose between: only the server of a web page offers smaller streams.
func hasQualities(_ streams: [PlaybackStream]) -> Bool { streams.contains { $0.height != nil } }

/// How `stream` reaches the player, in a word: the file as it is, the film's picture in the server's stream, or converted, and
/// why.
func how(_ stream: PlaybackStream) -> String {
    if stream.method == .directPlay { return "Direct" }
    if !stream.converted && copiesPicture(stream.url) { return "Repackaged" }
    return "Converted (\(stream.quality ?? conversionReason(stream.url)))"
}

/// Why the server converts the picture, from the reasons it writes into its address.
private func conversionReason(_ url: String) -> String {
    let parts = url.lowercased().split(whereSeparator: { $0 == "?" || $0 == "&" })
    let reasons = parts.first { $0.hasPrefix("transcodereasons=") }?.dropFirst("transcodereasons=".count) ?? ""
    let words: [(reason: String, word: String)] = [
        ("containerbitrate", "network too slow for it"), ("videocodec", "video codec"), ("videorange", "HDR kind"),
        ("videoprofile", "video profile"), ("videolevel", "video level"), ("subtitle", "subtitles"), ("interlaced", "interlaced"),
        ("anamorphic", "anamorphic"), ("videobitrate", "bitrate"),
    ]
    if let found = words.first(where: { reasons.contains($0.reason) }) { return found.word }
    // Asked again after it didn't play.
    return parts.contains("allowvideostreamcopy=false") ? "after an error" : "by the server"
}

/// What is happening, for the menu (and for a picture of it sent to whoever looks into a stutter): no address.
func statusLine(how: String, stats: StreamStats?) -> String {
    var parts = [how]
    if let stats {
        if stats.width > 0 { parts.append("\(stats.width)x\(stats.height)") }
        if stats.bitrate > 0 { parts.append("\(oneDecimal(Double(stats.bitrate) / 1_000_000)) Mbps") }
        if stats.speed > 0 { parts.append("server \(oneDecimal(stats.speed))x") }
        parts.append("\(stats.droppedFrames) of \(stats.frames) frames dropped")
        parts.append("\(Int(stats.loadedSeconds)) s loaded")
    }
    return parts.joined(separator: " · ")
}

private func oneDecimal(_ value: Double) -> String {
    let tenths = Int((value * 10).rounded())
    return "\(tenths / 10).\(tenths % 10)"
}
