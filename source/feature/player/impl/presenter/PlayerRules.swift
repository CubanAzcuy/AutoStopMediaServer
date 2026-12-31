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

// What may happen next: where Back and the next episode lead, what a timed account may do, what is reported.
extension PlayerPresenter {
    /// The page that takes the player's place once `title` played to the end. Nil when going back is enough: to the grid (which swaps what
    /// was watched), or to the title's page that opened the player. A show's page for an episode in the full app.
    func pageAfter(_ title: MediaItem, opened: TitlePlayer, active: AccountSession) -> TitleDetails? {
        if active.isGrid || opened.fromDetails { return nil }
        if !active.isSimpleApp, title.type == .episode, let seriesId = title.seriesId { return TitleDetails(itemId: seriesId) }
        return TitleDetails(itemId: title.id)
    }

    func playerFor(_ episode: MediaItem, opened: TitlePlayer) -> TitlePlayer {
        let resume = episode.userData.resumePosition ?? .zero
        return TitlePlayer(itemId: episode.id, startMs: milliseconds(resume), fromDetails: opened.fromDetails)
    }

    /// Whether `episode` may be started now: the time isn't over, and what's left of it fits.
    func mayPlay(_ episode: MediaItem, clock: any WatchClock, session: WatchSession? = nil) -> Bool {
        let length = episode.runtime.map { max($0 - (episode.userData.resumePosition ?? .zero), .zero) }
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
        case .active: "Rewind is off: less than \(TimeGrace.rewindBuffer.components.seconds / 60) minutes left"
        }
    }

    /// The notice is part of the controls: hidden ones show the title and time.
    func shownForNotice(_ controls: Controls) -> Controls {
        Controls(shown: max(controls.shown, .timeline), presses: controls.presses + 1)
    }

    func chapterStartsOf(_ item: MediaItem?) -> [Int64] {
        (item?.chapters ?? []).map { milliseconds($0.start) }.sorted()
    }

    /// What's playing and where it is, to report (the reporter says which event it is); nil before there's anything.
    func reportOf(_ kept: Kept, _ player: PlaybackController) -> PlaybackReport? {
        guard let title = kept.item, let playing = kept.streams.playing else { return nil }
        let picks = kept.streams.picks
        return PlaybackReport(itemId: title.id, event: .progress, position: .milliseconds(player.positionMs), duration: title.runtime,
                              paused: !player.engine.playWhenReady, stream: playing, versionId: picks.versionId ?? title.versions.first?.id,
                              audioId: picks.audioId, subtitleId: picks.subtitleId)
    }
}
