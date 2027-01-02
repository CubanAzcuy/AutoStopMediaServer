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

/// How long the stream left by a smooth switch is kept converting: the new one is ready well before
/// (the web page gives up at 30 s).
let smoothSwitchEndMs: UInt64 = 60_000

// What the video player is told: which stream to play, and whether going back is allowed.
extension PlayerPresenter {
    /// The picked stream plays (another one switches, keeping the place).
    /// A subtitle file picked for a directly played stream is loaded with it.
    func playsPickedStream(_ scene: PlayerScene) {
        let held = scene.held
        let controller = scene.controller
        let kind = scene.active.kind
        let shownItem = held.kept.value.item
        let shownStream = held.kept.value.streams.playing
        let sidecar = sidecarOf(shownItem, held.kept.value.streams, kind: kind)
        LaunchedEffect(
            AnyHashable([
                AnyHashable(controller.value.map { ObjectIdentifier($0) }),
                AnyHashable(shownStream),
                AnyHashable(shownItem), AnyHashable(sidecar),
            ])
        ) { _ in
            let kept = held.kept.value
            if let made = controller.value, let playing = kept.streams.playing,
                let title = kept.item
            {
                scene.reporter.switching(to: playing, position: .milliseconds(made.positionMs))
                guard await endsLeft(scene, for: playing, smoothly: kept.switchSmoothly) else {
                    return
                }
                scene.conversions.opened(playing)
                made.play(
                    playing,
                    startMs: held.startMs.value,
                    title: title.name,
                    startPaused: held.paused.value,
                    subtitle: sidecarOf(title, kept.streams, kind: kind),
                    smoothly: kept.switchSmoothly,
                )
            }
        }
    }

    /// Ends the conversion of the stream being left. False: the switch was given up while waiting.
    @MainActor
    private func endsLeft(_ scene: PlayerScene, for playing: PlaybackStream, smoothly: Bool) async
        -> Bool
    {
        let library = scene.session.repository
        if smoothly {
            // The stream playing goes on until the new one is ready, so its conversion ends only a
            // while later.
            if let left = scene.conversions.leaving(for: playing) {
                Task {
                    try? await Task.sleep(nanoseconds: smoothSwitchEndMs * 1_000_000)
                    await library.endConversion(playSessionId: left)
                }
            }
        } else if let ending = endConversion(scene.conversions, for: playing, library: library) {
            await ending.value
            return !Task.isCancelled
        }
        return true
    }

    func followsRewindRule(_ scene: PlayerScene) {
        let held = scene.held
        let controller = scene.controller
        let rewindAllowed = scene.rewindAllowed
        let scan = scene.scan
        // Low on time: the system's keys stop going back too; with more time they may again.
        LaunchedEffect(
            AnyHashable([
                AnyHashable(rewindAllowed),
                AnyHashable(controller.value.map { ObjectIdentifier($0) }),
            ])
        ) { _ in
            controller.value?.engine.setSessionGoesBack(rewindAllowed)
        }
        // A tape still rewinding when the time gets low stops, and it plays on.
        LaunchedEffect(AnyHashable([AnyHashable(rewindAllowed), AnyHashable(scan)])) { _ in
            if !rewindAllowed && scan?.direction == .rewind {
                controller.value?.playNormally()
                sayRewindOff(held, clock: scene.session.watchClock)
            }
        }
    }

    func sayRewindOff(_ held: PlayerKept, clock: any WatchClock) {
        held.notice.value = rewindOffText(clock.session)
        held.controls.value = shownForNotice(held.controls.value)
    }
}
