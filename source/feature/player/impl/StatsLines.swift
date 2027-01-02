import FeaturePlayerApi
import SdkApi

// The "stats for nerds" lines: what is known, one fact group a line, nothing that names the server,
// the account or the film.

/// What the player knows of the film and of how it came to play: fixed until the stream or the
/// picks change.
public struct StatsFacts: Hashable, Sendable {
    public var stream: PlaybackStream
    public var version: MediaVersion?
    public var audioId: String?
    /// From opening the player to the server's answer.
    public var answerMs: Int?
    /// The quality steps taken by themselves and the retries after errors, oldest first.
    public var steps: [String]

    public init(
        stream: PlaybackStream,
        version: MediaVersion? = nil,
        audioId: String? = nil,
        answerMs: Int? = nil,
        steps: [String] = [],
    ) {
        self.stream = stream
        self.version = version
        self.audioId = audioId
        self.answerMs = answerMs
        self.steps = steps
    }
}

/// The readings the panel keeps while it is open, one a second.
struct StatsHistory: Equatable {
    static let bufferKept = 60
    /// Ten seconds lie between eleven readings.
    static let framesKept = 11

    var buffer: [Double] = []
    var dropped: [Int] = []

    mutating func add(_ stats: StreamStats?) {
        guard let stats else { return }
        if let loaded = stats.loadedSeconds {
            buffer = Array((buffer + [loaded]).suffix(Self.bufferKept))
        }
        if let count = stats.droppedFrames {
            dropped = Array((dropped + [count]).suffix(Self.framesKept))
        }
    }
}

/// Where the picture is drawn: the panel's room, in points, and the screen's pixels to a point.
struct StatsScreen: Equatable {
    var width: Double
    var height: Double
    var pixelRatio: Double
}

/// Pauses shown, the last ones.
private let pausesShown = 5

func statsLines(
    _ facts: StatsFacts,
    stats: StreamStats?,
    history: StatsHistory,
    screen: StatsScreen?,
) -> [String] {
    let lines: [String?] = [
        "Playing: " + how(facts.stream),
        bufferLine(stats),
        sparkline(history.buffer),
        connectionLine(facts, stats),
        segmentLine(stats),
        stats?.openRequests.map { "Open requests: \($0)" },
        pausesLine(stats),
    ]
    let rest: [String?] = [
        fileLine(facts.version),
        soundLine(facts),
        receivedLine(facts, stats),
        plain(stats?.decoder).map { "Decoder: \($0)" },
        shownLine(stats, screen),
        framesLine(stats, history),
        errorsLine(stats),
        stats?.keepsUp.map { "Likely to keep up: \($0 ? "yes" : "no")" },
        startLine(facts, stats),
    ]
    return lines.compactMap { $0 } + pauseLines(stats) + rest.compactMap { $0 } + facts.steps
}

private func bufferLine(_ stats: StreamStats?) -> String? {
    stats?.loadedSeconds.map { "Buffer: \(tenths($0)) s ahead" }
}

/// Seconds loaded ahead over the last minute, as blocks: a full one is 30 s or more.
private func sparkline(_ seconds: [Double]) -> String? {
    guard seconds.count > 1 else { return nil }
    let blocks: [Character] = ["▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"]
    return String(seconds.map { blocks[min(max(Int($0 / 30 * 8), 0), 7)] })
}

private func connectionLine(_ facts: StatsFacts, _ stats: StreamStats?) -> String? {
    var parts: [String] = []
    if let arriving = stats?.arrivalBitrate, arriving > 0 {
        parts.append("\(megabits(arriving)) arriving")
    }
    if let film = facts.version?.bitrateBps, film > 0 {
        parts.append("film \(megabits(Int(film)))")
    }
    if facts.stream.format == .hls, let speed = stats?.speed, speed > 0 {
        parts.append("server \(tenths(speed))x")
    }
    return parts.isEmpty ? nil : "Connection: " + parts.joined(separator: ", ")
}

private func segmentLine(_ stats: StreamStats?) -> String? {
    guard let load = stats?.loadMs else { return nil }
    guard let wait = stats?.waitMs else { return "Last segment: \(load) ms loading" }
    return "Last segment: \(wait) ms waiting + \(load) ms loading"
}

private func pausesLine(_ stats: StreamStats?) -> String? {
    guard let pauses = stats?.pauses else { return nil }
    let total = pauses.compactMap(\.lengthMs).reduce(0, +)
    return pauses.isEmpty
        ? "Pauses: none" : "Pauses: \(pauses.count), \(tenths(Double(total) / 1000)) s in all"
}

private func pauseLines(_ stats: StreamStats?) -> [String] {
    (stats?.pauses ?? []).suffix(pausesShown)
        .map { pause in
            let length = pause.lengthMs.map { "\(tenths(Double($0) / 1000)) s" } ?? "still"
            return
                """
                  at \(filmTime(pause.atSeconds)): \(length), \(tenths(pause.aheadBeforeSeconds)) \
                s ahead before, \(pause.waitedFor.rawValue)
                """
        }
}

private func fileLine(_ version: MediaVersion?) -> String? {
    guard let version else { return nil }
    let video = version.video
    var parts = [plain(version.container), plain(video?.codec), plain(video?.profile)]
        .compactMap { $0 }
    if let depth = video?.bitDepth { parts.append("\(depth)-bit") }
    if let video, video.isHdr { parts.append(rangeName(video)) }
    if let width = video?.width, let height = video?.height { parts.append("\(width)x\(height)") }
    if let rate = video?.frameRate, rate > 0 { parts.append("\(thousandths(rate)) fps") }
    if let bitrate = version.bitrateBps, bitrate > 0 { parts.append(megabits(Int(bitrate))) }
    return parts.isEmpty ? nil : "File: " + parts.joined(separator: " · ")
}

private func rangeName(_ video: VideoTrack) -> String {
    switch video.range {
        case .sdr: "SDR"
        case .hdr10: "HDR10"
        case .hdr10Plus: "HDR10+"
        case .hlg: "HLG"
        case .dolbyVision: "Dolby Vision" + (video.dolbyVision?.profile.map { " P\($0)" } ?? "")
    }
}

private func soundLine(_ facts: StatsFacts) -> String? {
    guard let version = facts.version else { return nil }
    guard
        let audio = version.audio.first(where: { $0.id == facts.audioId }) ?? version.audio.first(
            where: \.isDefault
        ) ?? version.audio.first
    else { return nil }
    var parts = [plain(audio.codec)].compactMap { $0 }
    if let channels = audio.channels { parts.append("\(channels) channels") }
    return parts.isEmpty ? nil : "Sound: " + parts.joined(separator: " · ")
}

private func receivedLine(_ facts: StatsFacts, _ stats: StreamStats?) -> String? {
    var parts: [String] = []
    if let stats, stats.width > 0 { parts.append("\(stats.width)x\(stats.height)") }
    let codecs = [plain(stats?.videoCodec), plain(stats?.audioCodec)].compactMap { $0 }
        .joined(separator: ", ")
    if !codecs.isEmpty { parts.append(codecs) }
    if let bitrate = stats?.bitrate, bitrate > 0 { parts.append(megabits(bitrate)) }
    if facts.stream.format == .hls, let container = plain(facts.stream.container) {
        parts.append("\(container) segments")
    }
    return parts.isEmpty ? nil : "Received: " + parts.joined(separator: " · ")
}

/// The picture fitted whole into the screen.
private func shownLine(_ stats: StreamStats?, _ screen: StatsScreen?) -> String? {
    guard let screen, let stats, stats.width > 0, stats.height > 0 else { return nil }
    let scale = min(screen.width / Double(stats.width), screen.height / Double(stats.height))
    let width = Int((Double(stats.width) * scale).rounded())
    let height = Int((Double(stats.height) * scale).rounded())
    return "Shown at: \(width)x\(height) · \(tenths(stats.pixelRatio ?? screen.pixelRatio))x pixels"
}

private func framesLine(_ stats: StreamStats?, _ history: StatsHistory) -> String? {
    guard let stats, let dropped = stats.droppedFrames else { return nil }
    let lately = history.dropped.last.map { max($0 - (history.dropped.first ?? $0), 0) } ?? 0
    let shown = stats.frames.flatMap { $0 > 0 ? " of \($0)" : nil } ?? ""
    let rate = stats.framesPerSecond.map { ", \(thousandths($0)) fps" } ?? ""
    return "Frames: \(dropped)\(shown) dropped, \(lately) in the last 10 s\(rate)"
}

private func errorsLine(_ stats: StreamStats?) -> String? {
    guard let errors = stats?.loadErrors, errors > 0 else { return nil }
    return "Load errors: \(errors)"
}

private func startLine(_ facts: StatsFacts, _ stats: StreamStats?) -> String? {
    var parts: [String] = []
    if let answer = facts.answerMs { parts.append("server \(answer) ms") }
    if let loading = stats?.loadingMs { parts.append("loading \(loading) ms") }
    if let picture = stats?.firstPictureMs { parts.append("first picture \(picture) ms") }
    return parts.isEmpty ? nil : "Start: " + parts.joined(separator: ", ")
}

/// The lines by how much they matter, told by how they begin. What begins like none of these (the
/// steps taken) matters least.
private let mostImportantFirst = [
    "Playing", "Buffer", "Pauses", "Connection", "Frames", "Decoder", "Load errors", "Received",
    "File", "  at ",
    "Sound", "Last segment", "Likely", "Open requests", "Shown at", "Start", "▁▂▃▄▅▆▇█",
]

/// What of `lines` fits `rows` rows of `columns` characters, the most important, in the order they
/// were; a long line wraps. Among lines that matter the same (pauses, steps) the newest are kept.
func statsThatFit(_ lines: [String], rows: Int, columns: Int) -> [String] {
    let ranked = lines.enumerated()
        .map { index, line in
            let rank = mostImportantFirst.firstIndex {
                line.hasPrefix($0) || ($0.first == "▁" && $0.contains(line.first ?? " "))
            }
            return (index: index, rank: rank ?? mostImportantFirst.count)
        }
    var left = rows
    var kept: Set<Int> = []
    for line in ranked.sorted(by: { ($0.rank, -$0.index) < ($1.rank, -$1.index) }) {
        let needed = max(1, (lines[line.index].count + max(columns, 1) - 1) / max(columns, 1))
        if needed > left { break }
        left -= needed
        kept.insert(line.index)
    }
    return lines.indices.filter { kept.contains($0) }.map { lines[$0] }
}

/// A short name the server or the browser gave (a codec, a container); anything that could be an
/// address, a path or a key is left out.
private func plain(_ word: String?) -> String? {
    guard let word, !word.isEmpty, word.count <= 40,
        word.allSatisfy({ $0.isLetter || $0.isNumber || " .,-_+".contains($0) })
    else { return nil }
    return word
}

private func megabits(_ bits: Int) -> String { "\(tenths(Double(bits) / 1_000_000)) Mbps" }

private func tenths(_ value: Double) -> String {
    let tenths = Int((value * 10).rounded())
    return "\(tenths / 10).\(tenths % 10)"
}

/// Up to three places, without the noughts: 23.976, 25.
private func thousandths(_ value: Double) -> String {
    let all = Int((value * 1000).rounded())
    var places = String(1000 + all % 1000).dropFirst()
    while places.last == "0" { places = places.dropLast() }
    return places.isEmpty ? "\(all / 1000)" : "\(all / 1000).\(places)"
}

private func filmTime(_ seconds: Double) -> String {
    let whole = Int(seconds)
    let tail = String(100 + whole % 60).dropFirst()
    return "\(whole / 3600):\(String(100 + whole / 60 % 60).dropFirst()):\(tail)"
}
