import FeaturePlayerApi

/// One mpv's playback as far as mpv has told it, and the commands it is to get. A value with no
/// mpv, channel or clock in it: whoever owns it sends the commands and hands in what comes back.
/// The same split as the video library's `MpvSession` for libmpv.
struct MpvPlayback {
    /// What mpv is asked to tell whenever it changes.
    static let observed = [
        "pause", "eof-reached", "paused-for-cache", "time-pos", "duration", "track-list",
    ]
    /// A `loadfile` answered by an mpv too old to say which playlist entry it made: the next file
    /// read is taken for it.
    private static let anyEntry = -1

    private var lastId = 0
    private var loadId: Int?
    private var wanted: Int?
    private var started: Int?
    private var fileRead: Int?
    private var handedOver = false
    private var sidecar: SidecarSubtitle?
    private var startMs: Int64 = 0
    private var seekingTo: Int64?
    private var seekId: Int?
    private var waitingSeek: (toMs: Int64, exact: Bool)?
    private var failure: String?
    private var gone = false
    private var paused = false
    private var ended = false
    private var starved = false
    private var time = 0.0
    private var length = 0.0
    private var listed: [MpvTrack] = []
    private(set) var playWhenReady = true

    private var isLoaded: Bool {
        guard let wanted, let fileRead else { return false }
        return wanted == fileRead || wanted == Self.anyEntry || fileRead == Self.anyEntry
    }

    // MARK: What the player reads

    var status: VideoStatus {
        if let failure { return .failed(failure) }
        if gone || loadId == nil { return .idle }
        if !isLoaded { return .buffering }
        if ended { return .ended }
        if seekingTo != nil || starved { return .buffering }
        return paused ? .paused : .playing
    }

    var positionMs: Int64 {
        if !isLoaded { return waitingSeek?.toMs ?? startMs }
        if let seekingTo { return seekingTo }
        return milliseconds(ended && length > 0 ? length : time)
    }

    /// 0 until mpv knows.
    var durationMs: Int64 { milliseconds(length) }

    var tracks: [VideoEngineTrack] {
        listed.compactMap { track in
            let kind: VideoEngineTrack.Kind? =
                switch track.type {
                    case "video": .video
                    case "audio": .audio
                    case "sub": .subtitle
                    default: nil
                }
            guard let kind else { return nil }
            let label =
                !track.title.isEmpty
                ? track.title : !track.language.isEmpty ? track.language : "Track \(track.id)"
            return VideoEngineTrack(
                id: "\(track.id)",
                kind: kind,
                label: label,
                isSelected: track.selected,
                language: track.language,
                codec: track.codec,
                channels: track.channels,
                isDefault: track.isDefault,
                isForced: track.forced,
                fileID: track.fileIndex.map { "\($0)" } ?? "",
                isExternal: track.external,
            )
        }
    }

    private func milliseconds(_ seconds: Double) -> Int64 {
        seconds.isFinite && seconds > 0 ? Int64((seconds * 1000).rounded()) : 0
    }

    // MARK: What the player asks

    private mutating func command(_ arguments: MpvArgument...) -> MpvCommand {
        lastId += 1
        return MpvCommand(id: lastId, arguments: arguments)
    }

    /// Once the channel is open.
    mutating func connected() -> [MpvCommand] {
        var commands: [MpvCommand] = []
        for (number, name) in Self.observed.enumerated() {
            commands.append(command(.text("observe_property"), .whole(number + 1), .text(name)))
        }
        return commands
    }

    /// Everything mpv is told to open `source`; the last is `loadfile`. The headers go as a
    /// property over the channel, never as an argument of the program or a part of the address.
    mutating func open(_ source: VideoSource) -> [MpvCommand] {
        wanted = nil
        fileRead = nil
        handedOver = false
        sidecar = source.subtitle
        startMs = source.startPositionMs
        seekingTo = nil
        waitingSeek = nil
        failure = nil
        ended = false
        starved = false
        paused = false
        playWhenReady = true
        // Until mpv says where it is, it is where it was asked to start: never a moment at 0 for a
        // report to pick up.
        time = Double(source.startPositionMs) / 1000
        length = 0
        listed = []
        // A line break would end a header and start another.
        // By scalar: a carriage return and a line feed together are one character.
        let headers = source.headers.sorted { $0.key < $1.key }
            .map { header in
                String(
                    String.UnicodeScalarView(
                        "\(header.key): \(header.value)".unicodeScalars
                            .filter { $0 != "\r" && $0 != "\n" }
                    )
                )
            }
        var commands = [
            command(.text("set_property"), .text("http-header-fields"), .list(headers)),
            command(
                .text("set_property"),
                .text("start"),
                .text(startMs > 0 ? "\(Double(startMs) / 1000)" : "none"),
            ),
            command(.text("set_property"), .text("force-media-title"), .text(source.title)),
            // No subtitles until they are asked for, as the app's other players do.
            command(.text("set_property"), .text("aid"), .text("auto")),
            command(.text("set_property"), .text("sid"), .text("no")),
            command(.text("set_property"), .text("pause"), .flag(false)),
        ]
        let load = command(.text("loadfile"), .text(source.url), .text("replace"))
        loadId = load.id
        commands.append(load)
        return commands
    }

    mutating func play() -> [MpvCommand] {
        playWhenReady = true
        return [command(.text("set_property"), .text("pause"), .flag(false))]
    }

    mutating func pause() -> [MpvCommand] {
        playWhenReady = false
        return [command(.text("set_property"), .text("pause"), .flag(true))]
    }

    /// Before the file is read mpv can't seek: the place is kept until it is.
    mutating func seek(toMs: Int64, exact: Bool) -> [MpvCommand] {
        guard isLoaded else {
            if loadId != nil { waitingSeek = (toMs, exact) }
            return []
        }
        seekingTo = toMs
        ended = false
        let seek = command(
            .text("seek"),
            .number(Double(toMs) / 1000),
            .text(exact ? "absolute+exact" : "absolute+keyframes"),
        )
        seekId = seek.id
        return [seek]
    }

    mutating func setSpeed(_ speed: Float) -> [MpvCommand] {
        [command(.text("set_property"), .text("speed"), .number(Double(speed)))]
    }

    mutating func setMuted(_ muted: Bool) -> [MpvCommand] {
        [command(.text("set_property"), .text("mute"), .flag(muted))]
    }

    mutating func selectAudio(_ trackId: String) -> [MpvCommand] {
        guard let number = Int(trackId) else { return [] }
        return [command(.text("set_property"), .text("aid"), .whole(number))]
    }

    mutating func selectSubtitle(_ trackId: String?) -> [MpvCommand] {
        guard let trackId else {
            return [command(.text("set_property"), .text("sid"), .text("no"))]
        }
        guard let number = Int(trackId) else { return [] }
        return [command(.text("set_property"), .text("sid"), .whole(number))]
    }

    mutating func quit() -> [MpvCommand] { [command(.text("quit"))] }

    // MARK: What mpv says

    mutating func take(_ message: MpvMessage) -> [MpvCommand] {
        switch message {
            case .reply(let id, let error, let entry):
                return takeReply(id, error: error, entry: entry)
            case .event("start-file", let entry, _, _):
                started = entry ?? Self.anyEntry
                return []
            case .event("file-loaded", _, _, _):
                fileRead = started ?? Self.anyEntry
                return handOver()
            case .event("end-file", let entry, let reason, let error):
                fileEnded(entry, reason: reason, error: error)
                return []
            case .event("playback-restart", _, _, _):
                seekingTo = nil
                return []
            case .event: return []
            case .property(let name, let value): return take(name, value)
        }
    }

    private mutating func takeReply(_ id: Int?, error: String?, entry: Int?) -> [MpvCommand] {
        // A seek mpv refuses is never followed by `playback-restart`: it is still where it was.
        if id == seekId && error != nil { seekingTo = nil }
        guard id == loadId else { return [] }
        if let error {
            failure = error
            return []
        }
        wanted = entry ?? Self.anyEntry
        return handOver()
    }

    private mutating func fileEnded(_ entry: Int?, reason: String?, error: String?) {
        guard let wanted, entry == nil || entry == wanted || wanted == Self.anyEntry else { return }
        if reason == "error" {
            failure = error ?? "error"
        } else if reason == "eof" {
            ended = true
        }
    }

    /// Once the wanted file is read: its subtitle file, and a seek that waited. The subtitle's
    /// title is its id, which is how the app's track rules find it again.
    private mutating func handOver() -> [MpvCommand] {
        guard isLoaded, !handedOver else { return [] }
        handedOver = true
        var commands: [MpvCommand] = []
        if let sidecar {
            commands.append(
                command(
                    .text("sub-add"),
                    .text(sidecar.url),
                    .text("auto"),
                    .text(sidecar.id),
                    .text(sidecar.language ?? ""),
                )
            )
        }
        if let waiting = waitingSeek {
            waitingSeek = nil
            commands += seek(toMs: waiting.toMs, exact: waiting.exact)
        }
        return commands
    }

    private mutating func take(_ name: String, _ value: MpvProperty) -> [MpvCommand] {
        switch (name, value) {
            // Also the viewer's own pause in mpv's window, and mpv stopping on the last frame.
            case ("pause", .flag(let flag)):
                paused = flag
                if loadId != nil { playWhenReady = !flag }
            case ("eof-reached", .flag(let flag)): ended = flag
            case ("eof-reached", .none): ended = false
            case ("paused-for-cache", .flag(let flag)): starved = flag
            case ("time-pos", .number(let seconds)): time = seconds
            case ("duration", .number(let seconds)): length = seconds
            case ("track-list", .tracks(let tracks)): listed = tracks
            default: break
        }
        return []
    }

    /// The program ended without being asked to: the viewer closed its window, or it fell over.
    mutating func playerGone() { gone = true }

    /// It never started, or never listened.
    mutating func failed(_ why: String) { failure = why }
}
