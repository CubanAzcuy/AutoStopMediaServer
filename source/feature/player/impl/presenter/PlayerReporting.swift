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

// Where playback is, told to the server and the watch clock while the screen shows.
extension PlayerPresenter {
    /// Once the stream is ready, then every `reportEvery`. Not after the end or an error.
    func reportsPosition(_ scene: PlayerScene) {
        let held = scene.held
        let shownStream = held.kept.value.streams.playing
        // Taken as composed, as the key is: the task runs a little later, when a value may already
        // belong to the next key.
        let shownController = scene.controller.value
        let reportable = shownStream != nil && held.failure.value == nil && !held.ended.value
        let reportKey = AnyHashable([
            AnyHashable(shownController.map { ObjectIdentifier($0) }), AnyHashable(shownStream),
            AnyHashable(held.failure.value), AnyHashable(held.ended.value),
        ])
        StartedEffect(reportKey) {
            guard let made = shownController, reportable else { return }
            while made.engine.status != .playing && made.engine.status != .paused {
                do { try await Task.sleep(for: timings.readyPoll) } catch { return }
            }
            while !Task.isCancelled {
                if let report = reportOf(held.kept.value, made) { scene.reporter.playing(report) }
                do { try await Task.sleep(for: timings.reportEvery) } catch { return }
            }
        }
    }

    /// What's playing and where it is, to report (the reporter says which event it is); nil before
    /// there's anything.
    func reportOf(_ kept: Kept, _ player: PlaybackController) -> PlaybackReport? {
        guard let title = kept.item, let playing = kept.streams.playing else { return nil }
        let picks = kept.streams.picks
        return PlaybackReport(
            itemId: title.id,
            event: .progress,
            position: .milliseconds(player.positionMs),
            duration: title.runtime,
            paused: !player.engine.playWhenReady,
            stream: playing,
            versionId: picks.versionId ?? title.versions.first?.id,
            audioId: picks.audioId,
            subtitleId: picks.subtitleId,
        )
    }
}
