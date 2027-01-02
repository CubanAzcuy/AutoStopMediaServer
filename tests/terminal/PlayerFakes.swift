import CoreAiApi
import CoreHostApi
import CoreOutsidePlayerApi
import DataEmailApi
import Foundation

@testable import SharedApp

/// An mpv that is not real: the program that would be started, and the other end of its channel. It
/// answers a `loadfile` as mpv does (unless `refusesLoads`), ends on `quit`, and keeps every word
/// it was started with and every line it was sent.
final class FakeMpv: PlayerProcesses, PlayerChannels, @unchecked Sendable {
    private let lock = NSLock()
    private var runs: [FakeRun] = []
    private var places = 0
    var refusesLoads = false
    /// The length it says a loaded file has, in seconds.
    var length = 6_960.0
    /// False: it never ends by itself when asked to quit, and has to be stopped.
    var quitsWhenAsked = true

    var started: [FakeRun] { lock.withLock { runs } }
    var last: FakeRun { started[started.count - 1] }
    /// The folders made for channels that are still there.
    private(set) var placesLeft: Set<String> = []

    func start(program: String, arguments: [String], picture: PlayerPicture) throws
        -> any PlayerProcess
    {
        let run = FakeRun(mpv: self, program: program, arguments: arguments, picture: picture)
        lock.withLock {
            run.startedBeside = runs.filter { !$0.hasEnded }.count
            runs.append(run)
        }
        return run
    }

    func makePlace() throws -> ChannelPlace {
        let place: ChannelPlace = lock.withLock {
            places += 1
            return ChannelPlace(
                address: "/made-up/channel-\(places)/player",
                folder: "/made-up/channel-\(places)",
            )
        }
        lock.withLock { _ = placesLeft.insert(place.folder!) }
        return place
    }

    func open(_ place: ChannelPlace) throws -> any PlayerChannel {
        guard
            let run = started.first(where: {
                $0.arguments.contains("--input-ipc-server=" + place.address)
            })
        else { throw ChannelNotOpen() }
        return run
    }

    func remove(_ place: ChannelPlace) { lock.withLock { _ = placesLeft.remove(place.folder!) } }
}

/// One started fake mpv: its process and its channel.
final class FakeRun: PlayerProcess, PlayerChannel, @unchecked Sendable {
    let program: String
    let arguments: [String]
    let lines: AsyncStream<String>
    let processId: Int32 = 4_242
    private unowned let mpv: FakeMpv
    private let feed: AsyncStream<String>.Continuation
    private let lock = NSLock()
    private var received: [String] = []
    private var exit: Int32?
    private var waiting: [CheckedContinuation<Int32, Never>] = []
    private(set) var wasStopped = false
    private(set) var channelClosed = false
    private var entries = 0

    let picture: PlayerPicture
    /// How many other players were still running when this one started.
    var startedBeside = 0

    init(mpv: FakeMpv, program: String, arguments: [String], picture: PlayerPicture) {
        self.mpv = mpv
        self.picture = picture
        self.program = program
        self.arguments = arguments
        var made: AsyncStream<String>.Continuation!
        lines = AsyncStream { made = $0 }
        feed = made
    }

    /// Every line sent to it, as it came.
    var sentLines: [String] { lock.withLock { received } }

    /// The commands sent to it, each as its words.
    var commands: [[String]] { sentLines.compactMap(commandWords) }

    /// The commands named `name`, without the name.
    func commands(_ name: String) -> [[String]] {
        commands.filter { $0.first == name }.map { Array($0.dropFirst()) }
    }

    /// What a property was last set to.
    func lastSet(_ property: String) -> String? {
        commands("set_property").last { $0.first == property }?.last
    }

    var hasEnded: Bool { lock.withLock { exit != nil } }

    func ended() async -> Int32 {
        await withCheckedContinuation { continuation in
            let known: Int32? = lock.withLock {
                if exit == nil { waiting.append(continuation) }
                return exit
            }
            if let known { continuation.resume(returning: known) }
        }
    }

    func stop() {
        lock.withLock { wasStopped = true }
        end(code: 143)
    }

    /// As when the viewer closes its window.
    func end(code: Int32 = 0) {
        let resumed: [CheckedContinuation<Int32, Never>] = lock.withLock {
            guard exit == nil else { return [] }
            exit = code
            defer { waiting = [] }
            return waiting
        }
        feed.finish()
        for continuation in resumed { continuation.resume(returning: code) }
    }

    func send(_ line: String) {
        lock.withLock { received.append(line) }
        guard
            let whole = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
            let words = whole["command"] as? [Any],
            let id = whole["request_id"] as? Int
        else { return }
        switch words.first as? String {
            case "loadfile":
                if mpv.refusesLoads {
                    say(
                        #"{"request_id":\#(id),"error":"success","#
                            + #""data":{"playlist_entry_id":\#(nextEntry())}}"#
                    )
                    say(#"{"event":"start-file","playlist_entry_id":\#(entries)}"#)
                    say(
                        #"{"event":"end-file","playlist_entry_id":\#(entries),"reason":"error","#
                            + #""file_error":"loading failed"}"#
                    )
                } else {
                    say(
                        #"{"request_id":\#(id),"error":"success","#
                            + #""data":{"playlist_entry_id":\#(nextEntry())}}"#
                    )
                    say(#"{"event":"start-file","playlist_entry_id":\#(entries)}"#)
                    say(#"{"event":"file-loaded"}"#)
                    property("duration", "\(mpv.length)")
                    property(
                        "track-list",
                        #"[{"id":1,"type":"video","selected":true,"codec":"h264"},"#
                            + #"{"id":1,"type":"audio","selected":true,"lang":"eng","#
                            + #""codec":"aac"}]"#,
                    )
                    say(#"{"event":"playback-restart"}"#)
                }
            case "seek":
                say(#"{"request_id":\#(id),"error":"success"}"#)
                if let seconds = words.dropFirst().first as? Double {
                    property("time-pos", "\(seconds)")
                }
                say(#"{"event":"playback-restart"}"#)
            case "set_property":
                say(#"{"request_id":\#(id),"error":"success"}"#)
                if words.dropFirst().first as? String == "pause", let flag = words.last as? Bool {
                    property("pause", flag ? "true" : "false")
                }
            case "quit":
                if mpv.quitsWhenAsked { end() }
            default: say(#"{"request_id":\#(id),"error":"success"}"#)
        }
    }

    private func nextEntry() -> Int {
        lock.withLock {
            entries += 1
            return entries
        }
    }

    /// A line as mpv would write it.
    func say(_ line: String) { feed.yield(line) }

    /// `json`: the value as JSON ("12.5", "true").
    func property(_ name: String, _ json: String) {
        say(#"{"event":"property-change","id":1,"name":"\#(name)","data":\#(json)}"#)
    }

    func close() { lock.withLock { channelClosed = true } }
}

/// A computer with (or without) mpv.
struct FakePrograms: ProgramFinder {
    var installed = true

    func path(of program: String) -> String? { installed ? "/made-up/bin/" + program : nil }
}

struct FakeHints: InstallHints {
    func hint(for program: String) -> String { "Install it with: made-up-installer \(program)" }
}

struct NoEndingEmails: EndingReportEmails {
    func sendUnsent() {}
}

/// No model: as a build without a key. The presenters then don't offer it.
struct NoModel: LanguageModel {
    var displayName: String { "No model" }
    var downloadBytes: Int64 { 0 }
    var status: ModelStatus { .notDownloaded }
    var canAnswer: Bool { false }
    func observeStatus() -> AsyncStream<ModelStatus> {
        AsyncStream {
            $0.yield(.notDownloaded)
            $0.finish()
        }
    }
    func startDownload() {}
    func answer(_ instruction: String, maxTokens: Int, temperature: Double) async -> String? { nil }
    func unload() async {}
}

/// A model that says what the test sets; while `hold` it keeps its answer back.
final class FakeModel: LanguageModel, @unchecked Sendable {
    private let lock = NSLock()
    private var held = false
    private var answerText: String?
    private var asked: [String] = []

    init(reply: String?) { answerText = reply }

    var reply: String? {
        get { lock.withLock { answerText } }
        set { lock.withLock { answerText = newValue } }
    }
    var hold: Bool {
        get { lock.withLock { held } }
        set { lock.withLock { held = newValue } }
    }
    var instructions: [String] { lock.withLock { asked } }

    var displayName: String { "Test model" }
    var downloadBytes: Int64 { 0 }
    var status: ModelStatus { .ready }
    var canAnswer: Bool { true }
    func observeStatus() -> AsyncStream<ModelStatus> {
        AsyncStream {
            $0.yield(.ready)
            $0.finish()
        }
    }
    func startDownload() {}
    func unload() async {}

    func answer(_ instruction: String, maxTokens: Int, temperature: Double) async -> String? {
        lock.withLock { asked.append(instruction) }
        while hold && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
        return reply
    }
}

/// A command line's words as text. JSONDecoder tells JSON's true from 1 on every platform; Linux's
/// Foundation has no CFBoolean to ask.
private func commandWords(_ line: String) -> [String]? {
    guard let sent = try? JSONDecoder().decode(SentCommand.self, from: Data(line.utf8)) else {
        return nil
    }
    return sent.command.map(\.text)
}

private struct SentCommand: Decodable {
    var command: [SentWord]
}

private enum SentWord: Decodable {
    case flag(Bool)
    case number(Double)
    case text(String)
    case list([String])

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let flag = try? value.decode(Bool.self) {
            self = .flag(flag)
        } else if let number = try? value.decode(Double.self) {
            self = .number(number)
        } else if let list = try? value.decode([String].self) {
            self = .list(list)
        } else {
            self = .text(try value.decode(String.self))
        }
    }

    /// As the words were written before: whole numbers without a decimal point, lists joined by |.
    var text: String {
        switch self {
            case .flag(let flag): flag ? "true" : "false"
            case .number(let number):
                number == number.rounded() && abs(number) < 1e15
                    ? String(Int64(number)) : "\(number)"
            case .text(let text): text
            case .list(let list): list.joined(separator: "|")
        }
    }
}
