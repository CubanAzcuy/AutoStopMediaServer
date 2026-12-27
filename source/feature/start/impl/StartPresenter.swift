import CoreNavigation
import CorePresenter
import CoreUILogic
import FeatureAccountsApi
import FeatureHomeApi
import FeatureServerAddApi
import FeatureStartApi
import SafeDI
import SwiftMultiplatformRuntime

/// How often the typing is updated: about once a frame.
private let frame = Duration.milliseconds(16)

/// How far the log has got: whole `lines`, then `characters` of the next.
private struct Typed: Equatable {
    var lines = 0
    var characters = 0
}

/// OK, kept for the typing to see: it is read between frames and never drawn.
private final class SkipRequest {
    var isAsked = false
}

/// Runs the boot animation and the `StartupCheck` at the same time, and only sets `StartState.destination` when BOTH are done, so whichever
/// is slower decides.
///
///     animation  ███████████████████████░░░░   (~2.5 s, or until skip)
///     checks     ██████░░░░░░░░░░░░░░░░░░░░░   (fast: the animation decides)
///     checks     ████████████████████████████████████  (slow: the checks decide)
///
/// If the check fails, it falls back to `StartDestination.addServer` rather than getting stuck.
@Instantiable
public struct StartPresenter: Presenter, Instantiable {
    @Received private let startupCheck: any StartupCheck
    private let phrases: any LoadingPhrases
    private let timing: BootTiming

    public init(startupCheck: any StartupCheck, phrases: any LoadingPhrases = DefaultLoadingPhrases(), timing: BootTiming = BootTiming()) {
        self.startupCheck = startupCheck
        self.phrases = phrases
        self.timing = timing
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<StartState, StartEvent> {
        let lines = rememberRetained { BootLines.pick(phrases: phrases) }
        let typed = rememberRetained { mutableStateOf(Typed()) }
        let destination = rememberRetained { mutableStateOf(StartDestination?.none) }
        let skip = rememberRetained { SkipRequest() }

        // Once: the boot log doesn't replay if this screen is ever shown again.
        StartedOnceEffect {
            let decided = await boot(lines, skip: skip, typed: typed)
            guard !Task.isCancelled else { return }
            destination.value = decided
            // Replaces the stack, so Back can't return to the boot screen. Home means the check already started the session.
            switch decided {
            case .addServer: navigator.goTo(ServerAdd())
            case .accounts: navigator.goTo(Accounts())
            case .home: navigator.goTo(Home())
            }
        }

        let eventSink = rememberEventSink { (event: StartEvent) in
            switch event {
            case .skip: skip.isAsked = true
            }
        }

        return Screen(StartState(lines: lines, done: typed.value.lines, typed: typed.value.characters, destination: destination.value), eventSink)
    }

    /// The checks run while the log types; both must be done.
    @MainActor
    private func boot(_ lines: [String], skip: SkipRequest, typed: MutableState<Typed>) async -> StartDestination {
        async let checked = decide()
        await typeOut(lines, skip: skip, typed: typed)
        return await checked
    }

    /// A failed check shouldn't strand the user here: add a server.
    private func decide() async -> StartDestination {
        do { return try await startupCheck.destination() } catch { return .addServer }
    }

    /// Plays the log by the clock: each tick works out where the log should be after the time passed, so a slow device skips characters
    /// instead of stretching the animation. Ends after the whole timeline (every line, its pause, then the end pause), or at once when
    /// skipped.
    @MainActor
    private func typeOut(_ lines: [String], skip: SkipRequest, typed: MutableState<Typed>) async {
        let clock = ContinuousClock()
        let start = clock.now
        let lineTimes = lines.map(timing.lineTime)
        let total = timing.total(lines)
        while !Task.isCancelled {
            let elapsed = clock.now - start
            if skip.isAsked || elapsed >= total {
                typed.value = Typed(lines: lines.count)
                return
            }
            // Walk the timeline: whole lines first, then characters into the current one.
            var rest = elapsed
            var done = 0
            while done < lines.count && rest >= lineTimes[done] {
                rest -= lineTimes[done]
                done += 1
            }
            let characters = done < lines.count ? min(Int(rest / timing.perCharacter), lines[done].count) : 0
            typed.value = Typed(lines: done, characters: characters)
            try? await Task.sleep(for: min(frame, total - elapsed))
        }
    }
}
