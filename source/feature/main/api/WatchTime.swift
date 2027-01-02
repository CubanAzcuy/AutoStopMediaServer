import CoreNavigation
import CorePresenter
import DataLibraryApi
import FeatureAccountsApi
import SwiftMultiplatformRuntime

/// A timed account's time, for a presenter: whether it's `timed` at all, its `minutesLeft` (nil:
/// not timed), why it's up (`timeUp`; nil while it isn't), and `confirmTimeUp` for OK on "Time's
/// up".
public struct WatchTime {
    public let timed: Bool
    public let minutesLeft: Int?
    public let timeUp: EndReason?
    public let confirmTimeUp: () -> Void
}

/// Follows `clock` (that of the session `session`; nil: none yet) while the screen is shown. OK on
/// "Time's up" ends the session and goes to Accounts.
@Composable
public func rememberWatchTime(
    _ clock: (any WatchClock)?,
    session: AnyHashable,
    navigator: any Navigator,
) -> WatchTime {
    let watching = remember(session) { mutableStateOf(clock?.session ?? .unlimited) }
    StartedEffect(session) {
        guard let clock else { return }
        for await now in clock.observeSession() {
            guard !Task.isCancelled else { return }
            watching.value = now
        }
    }
    let confirmTimeUp = {
        guard let clock, case .ended(let reason) = clock.session else { return }
        clock.end(why: reason.timeUpEnding)
        navigator.goTo(Accounts())
    }
    return switch watching.value {
        case .active(let minutesLeft):
            WatchTime(
                timed: minutesLeft != nil,
                minutesLeft: minutesLeft,
                timeUp: nil,
                confirmTimeUp: confirmTimeUp,
            )
        case .ended(let reason):
            WatchTime(timed: true, minutesLeft: 0, timeUp: reason, confirmTimeUp: confirmTimeUp)
    }
}
