import CoreHostApi
import CoreOutsidePlayerApi
import FeaturePlayerApi
import Foundation

/// Makes the terminal's video engines: mpv, found by name on this computer.
public final class MpvEngines: VideoEngineFactory, OutsidePlayers, @unchecked Sendable {
    public static let program = "mpv"

    private let programs: any ProgramFinder
    private let processes: any PlayerProcesses
    private let channels: any PlayerChannels
    private let hints: any InstallHints
    private let extraOptions: [String]
    private let lock = NSLock()
    private var closing: [Task<Void, Never>] = []
    private var made: [MpvEngine] = []
    private var wanted = PlayerPicture.ownWindow

    /// Where the next engine shows its video.
    public var picture: PlayerPicture {
        get { lock.withLock { wanted } }
        set { lock.withLock { wanted = newValue } }
    }

    /// `extraOptions`: more words for mpv, for a test that wants no window or sound.
    public init(
        programs: any ProgramFinder,
        processes: any PlayerProcesses,
        channels: any PlayerChannels,
        hints: any InstallHints,
        extraOptions: [String] = [],
    ) {
        self.programs = programs
        self.processes = processes
        self.channels = channels
        self.hints = hints
        self.extraOptions = extraOptions
    }

    /// Why nothing can be played here, with what to do about it; nil when mpv is there.
    public var missing: String? {
        programs.path(of: Self.program) == nil
            ? "mpv is not installed, and it plays the video. \(hints.hint(for: Self.program))" : nil
    }

    /// mpv draws picture subtitles itself.
    public var drawsPictureSubtitles: Bool { true }

    public func makeEngine(options: VideoEngineOptions) -> any VideoEngine {
        // Without mpv the engine says it failed; Play is refused before it comes to that. On the
        // terminal only one mpv at a time: the one before must have left the screen before the next
        // draws on it.
        let (picture, before) = lock.withLock { (wanted, wanted == .thisTerminal ? closing : []) }
        let engine = MpvEngine(
            program: programs.path(of: Self.program) ?? Self.program,
            extraOptions: extraOptions,
            picture: picture,
            after: before,
            processes: processes,
            channels: channels,
            onRelease: { [weak self] task in self?.lock.withLock { self?.closing.append(task) } },
        )
        lock.withLock { made.append(engine) }
        return engine
    }

    /// Every engine made so far, oldest first.
    public var engines: [MpvEngine] { lock.withLock { made } }

    /// Waits until every mpv that was let go of is gone.
    public func allClosed() async {
        let tasks = lock.withLock { closing }
        for task in tasks { await task.value }
    }
}
