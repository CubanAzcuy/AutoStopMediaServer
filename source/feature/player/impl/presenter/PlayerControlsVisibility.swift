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

// The controls over the video and the notice in them: when they show and when they hide by
// themselves.
extension PlayerPresenter {
    func clearsNotice(_ held: PlayerKept) {
        WhileSetEffect(held.notice.value) { _ in
            do { try await Task.sleep(for: timings.noticeFor) } catch { return }
            held.notice.value = nil
        }
    }

    func hidesControls(_ held: PlayerKept) {
        let hideKey = AnyHashable([
            AnyHashable(held.controls.value), AnyHashable(held.paused.value),
            AnyHashable(held.optionsOpen.value),
            AnyHashable(held.ended.value), AnyHashable(held.pointerHeld.value),
        ])
        StartedEffect(hideKey) {
            if held.controls.value.shown != .hidden && controlsMayHide(held) {
                do { try await Task.sleep(for: timings.controlsFor) } catch { return }
                held.controls.value.shown = .hidden
            }
        }
    }

    /// Whether the controls may hide by themselves.
    func controlsMayHide(_ held: PlayerKept) -> Bool {
        !held.paused.value && !held.optionsOpen.value && !held.ended.value
            && !held.pointerHeld.value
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

    /// The notice is part of the controls: hidden ones show the title and time.
    func shownForNotice(_ controls: Controls) -> Controls {
        Controls(shown: max(controls.shown, .timeline), presses: controls.presses + 1)
    }
}
