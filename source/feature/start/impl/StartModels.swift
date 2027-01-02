import CorePresenter
import FeatureStartApi

/// What the start screen shows: the boot log, `done` lines typed plus `typed` characters of the
/// next. `destination` is nil until both the animation and the startup checks have finished.
public struct StartState: UiState {
    public var lines: [String] = []
    public var done = 0
    public var typed = 0
    public var destination: StartDestination?

    public init(
        lines: [String] = [],
        done: Int = 0,
        typed: Int = 0,
        destination: StartDestination? = nil,
    ) {
        self.lines = lines
        self.done = done
        self.typed = typed
        self.destination = destination
    }
}

public enum StartEvent: UiEvent {
    /// OK, a tap or a click: finish the animation now (the checks still have to finish).
    case skip
}

/// The boot log's timeline: per character, the pause after each line, and the pause at the end
/// (~2.5 s in all).
public struct BootTiming: Sendable {
    public var perCharacter: Duration
    public var linePause: Duration
    public var endPause: Duration

    public init(
        perCharacter: Duration = .milliseconds(8),
        linePause: Duration = .milliseconds(90),
        endPause: Duration = .milliseconds(400),
    ) {
        self.perCharacter = perCharacter
        self.linePause = linePause
        self.endPause = endPause
    }

    /// How long `line` takes: its characters typed, then the pause after it.
    public func lineTime(_ line: String) -> Duration { perCharacter * line.count + linePause }

    /// The whole log: every line, then the end pause.
    public func total(_ lines: [String]) -> Duration {
        lines.reduce(endPause) { sum, line in sum + lineTime(line) }
    }
}
