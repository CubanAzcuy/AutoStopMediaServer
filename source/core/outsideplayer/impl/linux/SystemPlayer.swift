import CoreOutsidePlayerApi
import Foundation
import Glibc
import SafeDI

// A player started and talked to as Linux has it: `posix_spawn` and a Unix-domain socket. The same
// types are in the folders of the other systems; the build takes one folder.

/// How long a player asked to end gets before it is made to.
private let patience: TimeInterval = 2
/// A socket's path has room for this many bytes.
private let longestSocketPath = 100
/// The number a started player has the lifeline's file at.
private let lifelineFile: Int32 = 3
/// Both ends of the lifeline are kept above this number in the command, so that neither is the
/// number the player gets.
private let lowestKeptFile: Int32 = 10
/// The lifeline: a pipe nothing is ever written to. The command keeps the writing end for as long
/// as it lives and hands it to no program it starts; every started player gets the reading end,
/// which is at its end the moment the command is gone, however it went. Nil when the system gave no
/// pipe: then nothing ends such a player.
private let lifelinePipe: (reading: Int32, writing: Int32)? = makeLifeline()

private func makeLifeline() -> (reading: Int32, writing: Int32)? {
    var ends: [Int32] = [-1, -1]
    guard pipe(&ends) == 0 else { return nil }
    defer {
        Glibc.close(ends[0])
        Glibc.close(ends[1])
    }
    // Copies that close in every program started from here. The player's own copy is made as it
    // starts, and stays open there.
    let reading = fcntl(ends[0], F_DUPFD_CLOEXEC, lowestKeptFile)
    let writing = fcntl(ends[1], F_DUPFD_CLOEXEC, lowestKeptFile)
    guard reading >= 0, writing >= 0 else {
        if reading >= 0 { Glibc.close(reading) }
        if writing >= 0 { Glibc.close(writing) }
        return nil
    }
    return (reading, writing)
}

final class SpawnedPlayer: PlayerProcess, @unchecked Sendable {
    let processId: Int32
    private let end = ProcessEnd()

    init(processId: Int32) {
        self.processId = processId
        let end = end
        Thread.detachNewThread {
            var status: Int32 = 0
            while waitpid(processId, &status, 0) == -1 && errno == EINTR {}
            let signal = status & 0x7f
            end.set(signal == 0 ? (status >> 8) & 0xff : 128 + signal)
        }
    }

    var hasEnded: Bool { end.hasEnded }

    func ended() async -> Int32 { await end.wait() }

    func stop() {
        guard !end.hasEnded else { return }
        kill(processId, SIGTERM)
        let processId = processId
        let end = end
        DispatchQueue.global()
            .asyncAfter(deadline: .now() + patience) {
                if !end.hasEnded { kill(processId, SIGKILL) }
            }
    }
}

@Instantiable(fulfillingAdditionalTypes: [PlayerProcesses.self])
public struct SystemPlayerProcesses: PlayerProcesses, Instantiable {
    public init() {}

    public var lifeline: PlayerLifeline { lifelinePipe == nil ? .none : .file(lifelineFile) }

    /// With every signal as a new program has it (the command ignores some for itself), and nothing
    /// of the terminal to read. For a window of its own: in a process group of its own, so that a
    /// Ctrl-C or a hang-up meant for the terminal's command is not also the player's, and with
    /// nothing of the terminal to write. For this terminal: writing to the terminal the command is
    /// on (not to where the command's own output goes, which may be a file), and left in the
    /// command's group, which is the one the terminal tells of a new size. The command reads its
    /// keys one by one there, so Ctrl-C is a key of the command's and no signal to either.
    public func start(program: String, arguments: [String], picture: PlayerPicture) throws
        -> any PlayerProcess
    {
        var attributes = posix_spawnattr_t()
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        prepare(&attributes, for: picture)

        var files = posix_spawn_file_actions_t()
        posix_spawn_file_actions_init(&files)
        defer { posix_spawn_file_actions_destroy(&files) }
        posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(
            &files,
            1,
            picture == .thisTerminal ? "/dev/tty" : "/dev/null",
            O_WRONLY,
            0,
        )
        posix_spawn_file_actions_addopen(&files, 2, "/dev/null", O_WRONLY, 0)
        // The lifeline's reading end, open in the player at the number it is told. The writing end
        // stays the command's alone.
        if let lifelinePipe {
            posix_spawn_file_actions_adddup2(&files, lifelinePipe.reading, lifelineFile)
        }

        let words: [UnsafeMutablePointer<CChar>?] =
            ([program] + arguments).map { strdup($0) } + [nil]
        defer { for word in words { free(word) } }
        let variables: [UnsafeMutablePointer<CChar>?] =
            ProcessInfo.processInfo.environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { for variable in variables { free(variable) } }
        var processId: pid_t = 0
        guard posix_spawn(&processId, program, &files, &attributes, words, variables) == 0 else {
            throw PlayerNotStarted(program: program)
        }
        return SpawnedPlayer(processId: processId)
    }

    /// Every signal as a new program has it, and for a window of its own a process group of its own.
    private func prepare(_ attributes: inout posix_spawnattr_t, for picture: PlayerPicture) {
        var everySignal = sigset_t()
        var noSignal = sigset_t()
        sigfillset(&everySignal)
        sigemptyset(&noSignal)
        posix_spawnattr_setsigdefault(&attributes, &everySignal)
        posix_spawnattr_setsigmask(&attributes, &noSignal)
        posix_spawnattr_setpgroup(&attributes, 0)
        let ownGroup = picture == .ownWindow ? POSIX_SPAWN_SETPGROUP : 0
        posix_spawnattr_setflags(
            &attributes,
            Int16(ownGroup | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK),
        )
    }
}

/// One end of a Unix-domain socket, read on a thread of its own.
final class SocketChannel: PlayerChannel, @unchecked Sendable {
    let lines: AsyncStream<String>
    private let socket: Int32
    private let lock = NSLock()
    private var isOpen = true

    init(socket: Int32) {
        self.socket = socket
        let (stream, found) = AsyncStream<String>.makeStream()
        lines = stream
        Thread.detachNewThread {
            var cutter = LineCutter()
            var buffer = [UInt8](repeating: 0, count: 65536)
            while true {
                let count = read(socket, &buffer, buffer.count)
                if count < 0 && errno == EINTR { continue }
                if count <= 0 { break }
                for line in cutter.take(Data(buffer[0..<count])) { found.yield(line) }
            }
            found.finish()
            // Closed here and nowhere else, so that the number is not another file's by the time
            // this thread reads again.
            Glibc.close(socket)
        }
    }

    /// `MSG_NOSIGNAL`: a player that is gone makes a write fail, not end this command.
    func send(_ line: String) {
        lock.withLock {
            guard isOpen else { return }
            var bytes = Array((line + "\n").utf8)[...]
            while !bytes.isEmpty {
                let sent = bytes.withUnsafeBytes {
                    Glibc.send(socket, $0.baseAddress, $0.count, Int32(MSG_NOSIGNAL))
                }
                if sent < 0 && errno == EINTR { continue }
                if sent <= 0 { return }
                bytes = bytes.dropFirst(sent)
            }
        }
    }

    func close() {
        lock.withLock {
            guard isOpen else { return }
            isOpen = false
            // The reading thread wakes, finishes the lines and closes the socket.
            shutdown(socket, Int32(SHUT_RDWR))
        }
    }
}

@Instantiable(fulfillingAdditionalTypes: [PlayerChannels.self])
public struct SystemPlayerChannels: PlayerChannels, Instantiable {
    public init() {}

    /// A folder only this user can open, with the socket's name in it. In `XDG_RUNTIME_DIR`, which
    /// is this user's alone, where there is one; else in the temporary folder.
    public func makePlace() throws -> ChannelPlace {
        let name = unguessableName()
        let runtime = ProcessInfo.processInfo.environment["XDG_RUNTIME_DIR"]
            .flatMap { $0.isEmpty ? nil : $0 }
        var folder = (runtime ?? NSTemporaryDirectory()) + "/" + name
        if (folder + "/player").utf8.count > longestSocketPath { folder = "/tmp/" + name }
        try FileManager.default.createDirectory(
            atPath: folder,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700],
        )
        return ChannelPlace(address: folder + "/player", folder: folder)
    }

    public func open(_ place: ChannelPlace) throws -> any PlayerChannel {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array(place.address.utf8)
        guard path.count < MemoryLayout.size(ofValue: address.sun_path) else {
            throw ChannelNotOpen()
        }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }
        let socket = Glibc.socket(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0)
        guard socket >= 0 else { throw ChannelNotOpen() }
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(socket, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else {
            Glibc.close(socket)
            throw ChannelNotOpen()
        }
        return SocketChannel(socket: socket)
    }

    public func remove(_ place: ChannelPlace) {
        if let folder = place.folder { try? FileManager.default.removeItem(atPath: folder) }
    }
}
