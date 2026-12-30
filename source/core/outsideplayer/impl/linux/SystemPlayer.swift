import CoreOutsidePlayerApi
import Glibc
import Foundation
import SafeDI

// A player started and talked to as Linux has it: `posix_spawn` and a Unix-domain socket. The same types are in the folders of the other
// systems; the build takes one folder.

/// How long a player asked to end gets before it is made to.
private let patience: TimeInterval = 2
/// A socket's path has room for this many bytes.
private let longestSocketPath = 100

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
        let processId = processId, end = end
        DispatchQueue.global().asyncAfter(deadline: .now() + patience) {
            if !end.hasEnded { kill(processId, SIGKILL) }
        }
    }
}

@Instantiable(fulfillingAdditionalTypes: [PlayerProcesses.self])
public struct SystemPlayerProcesses: PlayerProcesses, Instantiable {
    public init() {}

    /// With every signal as a new program has it (the command ignores some for itself), and nothing of the terminal to read.
    /// For a window of its own: in a process group of its own, so that a Ctrl-C or a hang-up meant for the terminal's command is not also
    /// the player's, and with nothing of the terminal to write. For this terminal: writing to the terminal the command is on (not to
    /// where the command's own output goes, which may be a file), and left in the command's group, which is the one the terminal tells
    /// of a new size. The command reads its keys one by one there, so Ctrl-C is a key of the command's and no signal to either.
    public func start(program: String, arguments: [String], picture: PlayerPicture) throws -> any PlayerProcess {
        var attributes = posix_spawnattr_t()
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        var everySignal = sigset_t(), noSignal = sigset_t()
        sigfillset(&everySignal)
        sigemptyset(&noSignal)
        posix_spawnattr_setsigdefault(&attributes, &everySignal)
        posix_spawnattr_setsigmask(&attributes, &noSignal)
        posix_spawnattr_setpgroup(&attributes, 0)
        let ownGroup = picture == .ownWindow ? POSIX_SPAWN_SETPGROUP : 0
        posix_spawnattr_setflags(&attributes, Int16(ownGroup | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK))

        var files = posix_spawn_file_actions_t()
        posix_spawn_file_actions_init(&files)
        defer { posix_spawn_file_actions_destroy(&files) }
        posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&files, 1, picture == .thisTerminal ? "/dev/tty" : "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&files, 2, "/dev/null", O_WRONLY, 0)

        let words: [UnsafeMutablePointer<CChar>?] = ([program] + arguments).map { strdup($0) } + [nil]
        defer { for word in words { free(word) } }
        let variables: [UnsafeMutablePointer<CChar>?] = ProcessInfo.processInfo.variablesment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { for variable in variables { free(variable) } }
        var processId: pid_t = 0
        guard posix_spawn(&processId, program, &files, &attributes, words, variables) == 0 else {
            throw PlayerNotStarted(program: program)
        }
        return SpawnedPlayer(processId: processId)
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
        var feed: AsyncStream<String>.Continuation!
        lines = AsyncStream { feed = $0 }
        let found = feed!
        Thread.detachNewThread {
            var cutter = LineCutter()
            var buffer = [UInt8](repeating: 0, count: 65536)
            while true {
                let count = read(socket, &buffer, buffer.count)
                if count < 0 && errno == EINTR { continue }
                if count <= 0 { break }
                for line in cutter.take(Data(buffer[0 ..< count])) { found.yield(line) }
            }
            found.finish()
            // Closed here and nowhere else, so that the number is not another file's by the time this thread reads again.
            Glibc.close(socket)
        }
    }

    /// `MSG_NOSIGNAL`: a player that is gone makes a write fail, not end this command.
    func send(_ line: String) {
        lock.withLock {
            guard isOpen else { return }
            var bytes = Array((line + "\n").utf8)[...]
            while !bytes.isEmpty {
                let sent = bytes.withUnsafeBytes { Glibc.send(socket, $0.baseAddress, $0.count, Int32(MSG_NOSIGNAL)) }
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

    /// A folder only this user can open, with the socket's name in it. In `XDG_RUNTIME_DIR`, which is this user's alone, where there is one; else in the
    /// temporary folder.
    public func makePlace() throws -> ChannelPlace {
        let name = unguessableName()
        let runtime = ProcessInfo.processInfo.variablesment["XDG_RUNTIME_DIR"].flatMap { $0.isEmpty ? nil : $0 }
        var folder = (runtime ?? NSTemporaryDirectory()) + "/" + name
        if (folder + "/player").utf8.count > longestSocketPath { folder = "/tmp/" + name }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        return ChannelPlace(address: folder + "/player", folder: folder)
    }

    public func open(_ place: ChannelPlace) throws -> any PlayerChannel {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array(place.address.utf8)
        guard path.count < MemoryLayout.size(ofValue: address.sun_path) else { throw ChannelNotOpen() }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }
        let socket = Glibc.socket(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0)
        guard socket >= 0 else { throw ChannelNotOpen() }
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(socket, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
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
