import CoreNavigation
import CorePresenter
import CoreUILogic
import DataEmailApi
import DataLibraryApi
import FeatureMainApi
import FeaturePlayerApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

// What the controls, the end and an error do to what is kept.
extension PlayerPresenter {
    /// Whether the controls may hide by themselves.
    func controlsMayHide(_ held: PlayerKept) -> Bool {
        !held.paused.value && !held.optionsOpen.value && !held.ended.value && !held.pointerHeld.value
    }

    /// A mouse over the picture: the controls stay up while it moves and go when it rests.
    func pointer(_ use: PointerState, held: PlayerKept) {
        held.pointerHeld.value = use == .moving
        if use == .moving {
            held.controls.value = Controls(shown: .all, presses: held.controls.value.presses + 1)
        } else if use == .still && controlsMayHide(held) {
            held.controls.value.shown = .hidden
        }
    }

    func showStats(_ open: Bool, held: PlayerKept) {
        statsMemory.open = open
        held.statsOpen.value = open
    }

    func reachedEnd(held: PlayerKept, player: PlaybackController?, reporter: PlaybackReporter, clock: any WatchClock) {
        if held.ended.value { return }
        // A tape stops at its end.
        player?.playNormally()
        held.ended.value = true
        held.controls.value = Controls(shown: .all, presses: held.controls.value.presses + 1)
        if let player { reporter.stop(position: .milliseconds(player.positionMs)) }
        clock.stopped()
    }

    func tryAgain(held: PlayerKept, player: PlaybackController?) {
        guard held.failure.value != nil else { return }
        held.kept.value.steps.append("Tried again after an error")
        held.failure.value = nil
        held.paused.value = false
        player?.retry()
    }
}
