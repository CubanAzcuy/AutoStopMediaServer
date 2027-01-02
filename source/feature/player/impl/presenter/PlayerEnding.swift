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

// Playing to the end, and leaving a moment later.
extension PlayerPresenter {
    func leavesAtEnd(_ scene: PlayerScene) {
        let held = scene.held
        StartedEffect(AnyHashable([held.ended.value, held.optionsOpen.value])) {
            if held.ended.value && !held.optionsOpen.value {
                do { try await Task.sleep(for: timings.afterEnd) } catch { return }
                let page = held.kept.value.item.flatMap {
                    pageAfter($0, opened: scene.opened, active: scene.active)
                }
                scene.navigator.back()
                if let page { scene.navigator.push(page) }
            }
        }
    }

    func reachedEnd(
        held: PlayerKept,
        player: PlaybackController?,
        reporter: PlaybackReporter,
        clock: any WatchClock,
    ) {
        if held.ended.value { return }
        // A tape stops at its end.
        player?.playNormally()
        held.ended.value = true
        held.controls.value = Controls(shown: .all, presses: held.controls.value.presses + 1)
        if let player { reporter.stop(position: .milliseconds(player.positionMs)) }
        clock.stopped()
    }

    /// The page that takes the player's place once `title` played to the end. Nil when going back
    /// is enough: to the grid (which swaps what was watched), or to the title's page that opened
    /// the player. A show's page for an episode in the full app.
    func pageAfter(_ title: MediaItem, opened: TitlePlayer, active: AccountSession) -> TitleDetails?
    {
        if active.isGrid || opened.fromDetails { return nil }
        if !active.isSimpleApp, title.type == .episode, let seriesId = title.seriesId {
            return TitleDetails(itemId: seriesId)
        }
        return TitleDetails(itemId: title.id)
    }
}
