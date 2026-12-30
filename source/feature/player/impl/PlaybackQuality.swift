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

/// A film up to this is copied on any network that carries it.
private let ordinaryBitrate = 20_000_000

/// What the choice is made from.
struct Situation {
    var wish = QualityWish.auto
    /// Nil: nothing plays yet.
    var playing: Rung?
    var offered: Set<Rung>
    /// The film's own bitrate; nil: unknown.
    var filmBitrate: Int?
    var decodesWell = true
    /// What the network carries; nil: not measured.
    var measured: Int?
    var trouble: StreamTrouble?
    /// Tried for this film, and in trouble: not gone back to.
    var failed: Set<Rung> = []

    /// Within 70 % of what was measured, or nothing was.
    func fits(_ bitrate: Int) -> Bool { measured.map { bitrate <= $0 / 10 * 7 } ?? true }

    /// Copying the picture would be seen smoothly.
    var copyWell: Bool { offered.contains(.original) && decodesWell && !failed.contains(.original) }

    /// The best converted stream from `rung` down that the network carries; else the smallest there is.
    func converted(from rung: Rung) -> Rung? {
        let there = Rung.allCases.filter { $0 >= max(rung, .p1080) && offered.contains($0) && !failed.contains($0) }
        return there.first { fits($0.bitrate) } ?? there.last
    }
}

/// What to stream; nil: stay as it is.
///
/// Auto starts carefully: the film's own picture only when this device decodes it well and it is of an ordinary size the network
/// carries, or the network carries three times it. In trouble it goes down at once, except that a server too slow to convert is
/// relieved by copying, where that would be seen smoothly. It never goes back up to a way that was in trouble.
func chooseQuality(_ s: Situation) -> Rung? {
    var choice: Rung?
    switch s.wish {
    case .original:
        choice = s.offered.contains(.original) ? .original : s.converted(from: .p1080)
    case .p1080, .p720, .p480:
        let wanted: Rung = s.wish == .p1080 ? .p1080 : s.wish == .p720 ? .p720 : .p480
        choice = Rung.allCases.first { $0 >= wanted && s.offered.contains($0) }
    case .auto:
        if let playing = s.playing {
            guard let trouble = s.trouble else { return nil }
            if playing != .original, trouble == .server, s.copyWell, let film = s.filmBitrate, s.fits(film) {
                choice = .original
            } else if let lower = Rung(rawValue: playing.rawValue + 1) {
                let there = Rung.allCases.filter { $0 >= lower && s.offered.contains($0) && !s.failed.contains($0) }
                // Frames dropped from the film's own picture say nothing of the network.
                choice = playing == .original ? s.converted(from: lower) : there.first
            }
        } else {
            let carried = s.filmBitrate.map { film in
                film <= ordinaryBitrate && s.fits(film) || s.measured.map { $0 / 3 >= film } == true
            } ?? false
            choice = s.copyWell && carried ? .original : s.converted(from: .p1080) ?? (s.offered.contains(.original) ? .original : nil)
        }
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

/// Where `stream` stands; nil for a file played as it is, which a web page can't.
func rung(of stream: PlaybackStream) -> Rung? {
    switch stream.height {
    case 1080: .p1080
    case 720: .p720
    case 480: .p480
    default: stream.method == .directPlay ? nil : !stream.converted && copiesPicture(stream.url) ? .original : .p1080
    }
}

/// The stream of a rung: the smaller ones by their size, so that the plain converted one is only for when something fails.
func index(of rung: Rung, in streams: [PlaybackStream]) -> Int? {
    streams.firstIndex { stream in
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

/// One line on what is happening, for the menu (and for a picture of it sent to whoever looks into a stutter): no address.
func statusLine(converted: Bool, stats: StreamStats?) -> String {
    var parts = [converted ? "Converted" : "Original"]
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
