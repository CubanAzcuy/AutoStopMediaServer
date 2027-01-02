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

// What may happen next: where Back and the next episode lead, what a timed account may do, what is
// reported.
extension PlayerPresenter {
    func playerFor(_ episode: MediaItem, opened: TitlePlayer) -> TitlePlayer {
        let resume = episode.userData.resumePosition ?? .zero
        return TitlePlayer(
            itemId: episode.id,
            startMs: milliseconds(resume),
            fromDetails: opened.fromDetails,
        )
    }

    /// Whether `episode` may be started now: the time isn't over, and what's left of it fits.
    func mayPlay(_ episode: MediaItem, clock: any WatchClock, session: WatchSession? = nil) -> Bool
    {
        let length = episode.runtime.map {
            max($0 - (episode.userData.resumePosition ?? .zero), .zero)
        }
        if case .ended = session ?? clock.session { return false }
        return clock.fits(length ?? .seconds(Int64.max))
    }

    /// Whether `event` moves to an earlier position (or an earlier episode).
    func goesBack(_ event: PlayerEvent, held: PlayerKept, positionMs: Int64) -> Bool {
        switch event {
            case .tapePressed(let direction): direction == .rewind
            case .skip(let forward): !forward
            case .seekTo(let target): target < positionMs
            case .previousChapter, .previousEpisode: true
            // Play pressed after the end starts again from the beginning.
            case .playPause: held.ended.value
            default: false
        }
    }

    func rewindOffText(_ session: WatchSession) -> String {
        switch session {
            case .ended: "Rewind is off: time's up"
            case .active:
                """
                Rewind is off: less than \(TimeGrace.rewindBuffer.components.seconds / 60) \
                minutes left
                """
        }
    }

    func chapterStartsOf(_ item: MediaItem?) -> [Int64] {
        (item?.chapters ?? []).map { milliseconds($0.start) }.sorted()
    }
}
