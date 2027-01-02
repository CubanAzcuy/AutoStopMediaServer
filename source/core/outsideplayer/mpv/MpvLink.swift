import CoreOutsidePlayerApi
import Foundation

/// One started mpv and the channel to it: starts it, sends lines (kept until the channel is open),
/// hands every line it writes to the main thread, and takes it down again. No rule of playback is
/// here.
final class MpvLink: @unchecked Sendable {
    /// How long mpv gets to open its channel, and between tries.
    private static let listensWithin: Duration = .seconds(10)
    private static let tryEvery: Duration = .milliseconds(50)
    /// How long mpv gets to end after `quit`, and after being stopped.
    private static let quitsWithin: Duration = .seconds(2)
    private static let stopsWithin: Duration = .seconds(4)

    /// What mpv is started with besides its channel. Its own keys and seek bar stay on. Without the
    /// user's mpv.conf and scripts, so that nothing of theirs keeps a position of its own, hands
    /// the address to another program or writes it down. Decoding by the hardware is off unless
    /// asked for: `auto-safe` uses it where mpv knows it works.
    static let options = [
        "--idle=yes", "--no-terminal", "--no-config", "--keep-open=yes", "--ytdl=no",
        "--save-position-on-quit=no",
        "--resume-playback=no", "--hwdec=auto-safe",
    ]
    /// The same mpv drawing the video on the terminal in coloured half blocks. It reads no keys
    /// there (they are the command's) and writes no messages of its own over the picture. The
    /// frames are read back from the hardware to draw them: `auto-copy-safe`.
    static let terminalOptions = [
        "--idle=yes", "--no-config", "--keep-open=yes", "--ytdl=no", "--save-position-on-quit=no",
        "--resume-playback=no",
        "--vo=tct", "--really-quiet", "--input-terminal=no", "--term-osd=no", "--osd-level=0",
        "--hwdec=auto-copy-safe",
    ]

    static func options(for picture: PlayerPicture) -> [String] {
        picture == .thisTerminal ? terminalOptions : options
    }

    /// What tells mpv where to listen, and what makes it end when the command is gone without
    /// stopping it: mpv quits when the one client it is handed (the lifeline's file, which never
    /// says anything) closes. The channel the command talks over stays the one mpv listens at.
    static func channelOptions(address: String, lifeline: PlayerLifeline) -> [String] {
        switch lifeline {
            case .file(let number):
                ["--input-ipc-server=" + address, "--input-ipc-client=fd://\(number)"]
            case .none, .system: ["--input-ipc-server=" + address]
        }
    }

    private let processes: any PlayerProcesses
    private let channels: any PlayerChannels
    private let lock = NSLock()
    private var place: ChannelPlace?
    private var process: (any PlayerProcess)?
    private var channel: (any PlayerChannel)?
    private var waiting: [String] = []
    private var closing = false
    private var reading: Task<Void, Never>?

    init(processes: any PlayerProcesses, channels: any PlayerChannels) {
        self.processes = processes
        self.channels = channels
    }

    /// The process, once started: for a test that looks at it.
    var started: (any PlayerProcess)? { lock.withLock { process } }

    /// Starts `program` once every task of `after` is done (an mpv before it that is still leaving
    /// the terminal). `onLine`: each line mpv writes; `onEnd`: the program is gone (`asked`:
    /// because of `close`), or `failure` says why it never played. Both on the main thread.
    func start(
        program: String,
        extraOptions: [String],
        picture: PlayerPicture = .ownWindow,
        after: [Task<Void, Never>] = [],
        onLine: @escaping @MainActor (String) -> Void,
        onEnd: @escaping @MainActor (_ asked: Bool, _ failure: String?) -> Void,
    ) {
        let arguments = Self.options(for: picture) + extraOptions
        // With nothing to wait for it is started before this returns.
        let first = after.isEmpty ? begin(program, arguments, picture) : nil
        if after.isEmpty && first == nil {
            Task { @MainActor in onEnd(false, "mpv could not be started") }
            return
        }
        let task = Task { [self] in
            var begun = first
            if begun == nil {
                for task in after { await task.value }
                if lock.withLock({ closing }) {
                    await MainActor.run { onEnd(true, nil) }
                    return
                }
                begun = begin(program, arguments, picture)
            }
            guard let made = begun else {
                await MainActor.run { onEnd(false, "mpv could not be started") }
                return
            }
            guard let channel = await opened(made.0, made.1) else {
                let asked = lock.withLock { closing }
                // Also when it was asked to close: `close` may have looked before there was a
                // program to stop.
                made.1.stop()
                if asked { channels.remove(made.0) }
                await MainActor.run {
                    onEnd(asked, asked ? nil : "mpv did not open its control channel")
                }
                return
            }
            await follow(channel, onLine: onLine)
            let asked = lock.withLock { closing }
            await MainActor.run { onEnd(asked, nil) }
        }
        lock.withLock { reading = task }
    }

    /// Sends what waited for the channel, then hands on what mpv writes until it closes it.
    private func follow(
        _ channel: any PlayerChannel,
        onLine: @escaping @MainActor (String) -> Void,
    ) async {
        let kept: [String] = lock.withLock {
            self.channel = channel
            defer { waiting = [] }
            return waiting
        }
        for line in kept { channel.send(line) }
        for await line in channel.lines {
            await MainActor.run { onLine(line) }
        }
    }

    /// A place for the channel and the program told to listen there; nil when it can't be started.
    private func begin(_ program: String, _ arguments: [String], _ picture: PlayerPicture) -> (
        ChannelPlace, any PlayerProcess
    )? {
        guard let place = try? channels.makePlace() else { return nil }
        let channelOptions = Self.channelOptions(
            address: place.address,
            lifeline: processes.lifeline,
        )
        guard
            let started = try? processes.start(
                program: program,
                arguments: arguments + channelOptions,
                picture: picture,
            )
        else {
            channels.remove(place)
            return nil
        }
        lock.withLock {
            self.place = place
            process = started
        }
        return (place, started)
    }

    /// Nil when mpv ended, was closed, or did not listen in time.
    private func opened(_ place: ChannelPlace, _ process: any PlayerProcess) async -> (
        any PlayerChannel
    )? {
        let until = ContinuousClock.now + Self.listensWithin
        while ContinuousClock.now < until {
            if process.hasEnded || lock.withLock({ closing }) { return nil }
            if let channel = try? channels.open(place) { return channel }
            try? await Task.sleep(for: Self.tryEvery)
        }
        return nil
    }

    func send(_ line: String) {
        let open: (any PlayerChannel)? = lock.withLock {
            if channel == nil && !closing { waiting.append(line) }
            return channel
        }
        open?.send(line)
    }

    /// What there is of mpv, taken out under the lock to be closed outside it.
    private struct Running {
        let process: (any PlayerProcess)?
        let channel: (any PlayerChannel)?
        let place: ChannelPlace?
        let reading: Task<Void, Never>?
    }

    /// Takes mpv down: `quitLine` asks it; if it is still there in a moment it is stopped. Returns
    /// when the program is gone and what was made for its channel is removed.
    func close(quitLine: String) async {
        let running = lock.withLock {
            closing = true
            waiting = []
            return Running(
                process: self.process,
                channel: self.channel,
                place: self.place,
                reading: self.reading,
            )
        }
        running.channel?.send(quitLine)
        if let process = running.process {
            if await !ends(process, within: Self.quitsWithin) {
                process.stop()
                _ = await ends(process, within: Self.stopsWithin)
            }
        }
        running.channel?.close()
        await running.reading?.value
        if let place = running.place { channels.remove(place) }
    }

    /// Looks again every few moments: waiting on the program's end itself could not be given up
    /// when the time is over.
    private func ends(_ process: any PlayerProcess, within limit: Duration) async -> Bool {
        let clock = ContinuousClock()
        let until = clock.now.advanced(by: limit)
        while !process.hasEnded && clock.now < until {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return process.hasEnded
    }
}
