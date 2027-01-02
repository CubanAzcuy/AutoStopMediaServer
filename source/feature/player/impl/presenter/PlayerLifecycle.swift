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

// What lives with the shown screen: the video player, and what happens when the screen goes.
extension PlayerPresenter {
    /// The video player holds a decoder: made while the screen shows, closed when it goes, after
    /// the server has been told where it stopped (`PlayerEngineEffect` says when). The system's
    /// keys go back only while the app's own rule lets a timed account rewind
    /// (`TimeGrace.canRewind`).
    func holdsVideoPlayer(_ scene: PlayerScene) {
        let held = scene.held
        let session = scene.session
        let controller = scene.controller
        PlayerEngineEffect(launch.engines) {
            let options = VideoEngineOptions(
                sessionGoesBack: TimeGrace.canRewind(session.watchClock.session)
            )
            let made = PlaybackController(engine: launch.engines.makeEngine(options: options))
            controller.value = made
            return {
                let position = made.positionMs
                if held.kept.value.streams.playing != nil {
                    held.startMs.value = position
                    // Rewinding pauses the player, but that isn't the viewer pausing.
                    held.paused.value = made.scan == nil && !made.engine.playWhenReady
                }
                scene.reporter.stop(position: .milliseconds(position))
                endConversion(scene.conversions, for: nil, library: session.repository)
                session.watchClock.stopped()
                held.failure.value = nil
                controller.value = nil
                made.close()
            }
        }
    }
}
