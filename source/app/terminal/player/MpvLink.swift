import CoreOutsidePlayerApi
import Foundation

/// One started mpv and the channel to it: starts it, sends lines (kept until the channel is open), hands every line it writes to the main
/// thread, and takes it down again. No rule of playback is here.
final class MpvLink: @unchecked Sendable {
    /// How long mpv gets to open its channel, and between tries.
    private static let listensWithin: Duration = .seconds(10)
    private static let tryEvery: Duration = .milliseconds(50)
    /// How long mpv gets to end after `quit`, and after being stopped.
    private static let quitsWithin: Duration = .seconds(2)
    private static let stopsWithin: Duration = .seconds(4)

    /// What mpv is started with besides its channel. Its own keys and seek bar stay on. Without the user's mpv.conf and scripts, so that
    /// nothing of theirs keeps a position of its own, hands the address to another program or writes it down.
    static let options = ["--idle=yes", "--no-terminal", "--no-config", "--keep-open=yes", "--ytdl=no", "--save-position-on-quit=no",
                          "--resume-playback=no"]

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

    /// Starts `program`. `onLine`: each line mpv writes; `onEnd`: the program is gone (`asked`: because of `close`), or `failure` says why
    /// it never played. Both on the main thread.
    func start(program: String, extraOptions: [String], onLine: @escaping @MainActor (String) -> Void,
               onEnd: @escaping @MainActor (_ asked: Bool, _ failure: String?) -> Void) {
        let made: (ChannelPlace, any PlayerProcess)
        do {
            let place = try channels.makePlace()
            do {
                made = (place, try processes.start(program: program, arguments: Self.options + extraOptions + ["--input-ipc-server=" + place.address]))
            } catch {
                channels.remove(place)
                throw error
            }
        } catch {
            Task { @MainActor in onEnd(false, "mpv could not be started") }
            return
        }
        lock.withLock {
            place = made.0
            process = made.1
        }
        let task = Task { [self] in
            guard let channel = await opened(made.0, made.1) else {
                let asked = lock.withLock { closing }
                if !asked { made.1.stop() }
                await MainActor.run { onEnd(asked, asked ? nil : "mpv did not open its control channel") }
                return
            }
            let kept: [String] = lock.withLock {
                self.channel = channel
                defer { waiting = [] }
                return waiting
            }
            for line in kept { channel.send(line) }
            for await line in channel.lines {
                await MainActor.run { onLine(line) }
            }
            let asked = lock.withLock { closing }
            await MainActor.run { onEnd(asked, nil) }
        }
        lock.withLock { reading = task }
    }

    /// Nil when mpv ended, was closed, or did not listen in time.
    private func opened(_ place: ChannelPlace, _ process: any PlayerProcess) async -> (any PlayerChannel)? {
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

    /// Takes mpv down: `quitLine` asks it; if it is still there in a moment it is stopped. Returns when the program is gone and what was
    /// made for its channel is removed.
    func close(quitLine: String) async {
        let (process, channel, place, reading): ((any PlayerProcess)?, (any PlayerChannel)?, ChannelPlace?, Task<Void, Never>?) = lock.withLock {
            closing = true
            waiting = []
            return (self.process, self.channel, self.place, self.reading)
        }
        channel?.send(quitLine)
        if let process {
            if await !ends(process, within: Self.quitsWithin) {
                process.stop()
                _ = await ends(process, within: Self.stopsWithin)
            }
        }
        channel?.close()
        await reading?.value
        if let place { channels.remove(place) }
    }

    private func ends(_ process: any PlayerProcess, within limit: Duration) async -> Bool {
        if process.hasEnded { return true }
        return await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                _ = await process.ended()
                return true
            }
            group.addTask {
                try? await Task.sleep(for: limit)
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
    }
}
