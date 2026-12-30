import CoreOutsidePlayerApi
import Foundation
import SafeDI

// A player started and talked to as Windows has it: Foundation's `Process` and a named pipe. The same types are in the folders of the
// other systems; the build takes one folder. Written for Windows and not yet built there.

/// How long a player asked to end gets before it is made to.
private let patience: TimeInterval = 2

final class StartedPlayer: PlayerProcess, @unchecked Sendable {
    private let process: Process
    private let end = ProcessEnd()

    init(process: Process) {
        self.process = process
        let end = end
        process.terminationHandler = { end.set($0.terminationStatus) }
    }

    var processId: Int32 { process.processIdentifier }
    var hasEnded: Bool { end.hasEnded }

    func ended() async -> Int32 { await end.wait() }

    func stop() {
        guard !end.hasEnded else { return }
        process.terminate()
    }
}

@Instantiable(fulfillingAdditionalTypes: [PlayerProcesses.self])
public struct SystemPlayerProcesses: PlayerProcesses, Instantiable {
    public init() {}

    /// A window program has no console, so the console's Ctrl-C is not sent to it. For this terminal the player writes to the console
    /// the command is on (`CONOUT$`: not to where the command's own output goes, which may be a file); the command reads its keys
    /// without the console's Ctrl-C handling, so that key is the command's.
    public func start(program: String, arguments: [String], picture: PlayerPicture) throws -> any PlayerProcess {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = picture == .thisTerminal ? FileHandle(forWritingAtPath: "CONOUT$") ?? FileHandle.nullDevice : FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let started = StartedPlayer(process: process)
        do { try process.run() } catch { throw PlayerNotStarted(program: program) }
        return started
    }
}

/// A named pipe opened as a file, read on a thread of its own.
final class PipeChannel: PlayerChannel, @unchecked Sendable {
    let lines: AsyncStream<String>
    private let pipe: FileHandle
    private let lock = NSLock()
    private var isOpen = true

    init(pipe: FileHandle) {
        self.pipe = pipe
        var feed: AsyncStream<String>.Continuation!
        lines = AsyncStream { feed = $0 }
        let found = feed!
        Thread.detachNewThread {
            var cutter = LineCutter()
            while true {
                let bytes = pipe.availableData      // waits; empty at the end
                if bytes.isEmpty { break }
                for line in cutter.take(bytes) { found.yield(line) }
            }
            found.finish()
        }
    }

    func send(_ line: String) {
        lock.withLock {
            guard isOpen else { return }
            try? pipe.write(contentsOf: Data((line + "\n").utf8))
        }
    }

    func close() {
        lock.withLock {
            guard isOpen else { return }
            isOpen = false
            try? pipe.close()
        }
    }
}

@Instantiable(fulfillingAdditionalTypes: [PlayerChannels.self])
public struct SystemPlayerChannels: PlayerChannels, Instantiable {
    public init() {}

    /// A pipe's name is its place; only its name keeps others out, so it is one nobody can guess. No folder.
    public func makePlace() throws -> ChannelPlace {
        ChannelPlace(address: "\\\\.\\pipe\\" + unguessableName(), folder: nil)
    }

    public func open(_ place: ChannelPlace) throws -> any PlayerChannel {
        guard let pipe = FileHandle(forUpdatingAtPath: place.address) else { throw ChannelNotOpen() }
        return PipeChannel(pipe: pipe)
    }

    public func remove(_ place: ChannelPlace) {}
}
