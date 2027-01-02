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

// What the user and the video player send.
extension PlayerPresenter {
    func handle(_ event: PlayerEvent, _ scene: PlayerScene) {
        let held = scene.held
        let session = scene.session
        let player = scene.controller.value
        // Every way of going back is refused here once it's off; the rest is handled as usual.
        if goesBack(event, held: held, positionMs: player?.positionMs ?? 0)
            && !TimeGrace.canRewind(session.watchClock.session)
        {
            sayRewindOff(held, clock: session.watchClock)
            return
        }
        if transport(event, held: held, player: player) { return }
        if onScreen(event, scene) { return }
        if picks(event, scene) { return }
        switch event {
            case .nextEpisode: goTo(held.kept.value.neighbours.next, scene)
            case .previousEpisode: goTo(held.kept.value.neighbours.previous, scene)
            case .ended:
                reachedEnd(
                    held: held,
                    player: player,
                    reporter: scene.reporter,
                    clock: session.watchClock,
                )
            case .playbackFailed(let error): failed(error, scene)
            case .reportBadEnding(let positionMs): reportBadEnding(positionMs, scene)
            default: break  // taken above
        }
    }

    /// Moving through the video, playing and pausing. False: not one of those.
    private func transport(_ event: PlayerEvent, held: PlayerKept, player: PlaybackController?)
        -> Bool
    {
        switch event {
            case .tapePressed(let direction): player?.tapePressed(direction)
            case .skip(let forward): player?.skip(forward: forward)
            case .skipEnded: player?.endSkipping()
            case .seekTo(let positionMs): player?.seek(toMs: positionMs)
            case .previousChapter:
                player?.seekToPreviousChapter(chapterStartsOf(held.kept.value.item))
            case .nextChapter: player?.seekToNextChapter(chapterStartsOf(held.kept.value.item))
            case .playPause: playPause(held: held, player: player)
            case .retry: tryAgain(held: held, player: player)
            default: return false
        }
        return true
    }

    private func playPause(held: PlayerKept, player: PlaybackController?) {
        if player?.scan != nil {
            player?.playNormally()
        } else if held.ended.value {
            player?.playAgain()
        } else {
            player?.togglePlayPause()
        }
    }

    /// What is over the video, and whether it plays. False: not one of those.
    private func onScreen(_ event: PlayerEvent, _ scene: PlayerScene) -> Bool {
        let held = scene.held
        switch event {
            case .pausedChanged(let paused): pausedChanged(paused, scene)
            case .replaying: held.ended.value = false
            case .showControls(let shown):
                held.controls.value = Controls(
                    shown: shown,
                    presses: held.controls.value.presses + 1,
                )
            case .hideControls: held.controls.value.shown = .hidden
            case .pointer(let use): pointer(use, held: held)
            case .optionsShown(let open): held.optionsOpen.value = open
            case .statsShown(let open): showStats(open, held: held)
            default: return false
        }
        return true
    }

    private func pausedChanged(_ paused: Bool, _ scene: PlayerScene) {
        scene.held.paused.value = paused
        if let player = scene.controller.value {
            scene.reporter.paused(position: .milliseconds(player.positionMs), paused: paused)
        }
    }

    /// The stream and what is picked of it. False: not one of those.
    private func picks(_ event: PlayerEvent, _ scene: PlayerScene) -> Bool {
        let held = scene.held
        switch event {
            case .streamTrouble(let trouble): stepDown(trouble, held: held)
            case .streamRoom(let bps): stepUp(bps, held: held)
            case .qualityPicked(let wish):
                pickQuality(wish, held: held, server: scene.active.baseUrl)
            case .streamSelected(let index):
                selectStream(index, held: held, player: scene.controller.value)
            case .optionPicked(let setting, let id): pickOption(setting, id, scene)
            default: return false
        }
        return true
    }

    /// Swaps this player for the episode's (BACK still goes to where the first one started).
    /// Without time for it, only leaves: the screen underneath says the time's up.
    func goTo(_ episode: MediaItem?, _ scene: PlayerScene) {
        guard let episode else { return }
        let allowed = mayPlay(episode, clock: scene.session.watchClock)
        scene.navigator.back()
        if allowed { scene.navigator.push(playerFor(episode, opened: scene.opened)) }
    }

    func failed(_ error: String, _ scene: PlayerScene) {
        scene.held.failure.value = failureText(error)
        if let player = scene.controller.value {
            scene.reporter.stop(position: .milliseconds(player.positionMs))
        }
        scene.session.watchClock.stopped()
    }

    func tryAgain(held: PlayerKept, player: PlaybackController?) {
        guard held.failure.value != nil else { return }
        held.kept.value.steps.append("Tried again after an error")
        held.failure.value = nil
        held.paused.value = false
        player?.retry()
    }

    func reportBadEnding(_ positionMs: Int64, _ scene: PlayerScene) {
        guard let title = scene.held.kept.value.item else { return }
        // Saved even if the screen goes; the email follows in the background.
        scene.session.endingReports.report(
            item: title,
            positionMs: positionMs,
            onSaved: { endingReportEmails.sendUnsent() },
        )
        scene.held.notice.value = "Thanks: the ending of \(title.name) is reported"
    }
}
