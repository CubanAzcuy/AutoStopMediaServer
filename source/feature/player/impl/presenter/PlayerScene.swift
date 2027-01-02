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

/// The player as one composition sees it: what it was opened with, what is kept for it, and the
/// values read as it was composed (effects are keyed by those, and a task runs a little later, when
/// a live value may already belong to the next key).
struct PlayerScene {
    let graph: SessionGraph
    let navigator: any Navigator
    let opened: TitlePlayer
    let session: SessionLibrary
    let active: AccountSession
    let held: PlayerKept
    let controller: MutableState<PlaybackController?>
    let scan: TapeScan?
    let watching: MutableState<WatchSession>
    let watchSession: WatchSession
    let rewindAllowed: Bool
    let tracks: TrackPicks
    let reporter: PlaybackReporter
    let conversions: Conversions
    let loader: LoadPlayback
}

// Making the scene, and what it follows from the start.
extension PlayerPresenter {
    func rememberScene(_ graph: SessionGraph, navigator: any Navigator) -> PlayerScene {
        let opened = launch.key
        let session = libraryProviders.library(for: graph)
        let held = rememberKept(startingAt: opened.startMs)
        let controller = remember { mutableStateOf(PlaybackController?.none) }
        let scan = controller.value?.scan
        let watching = remember { mutableStateOf(session.watchClock.session) }
        let watchSession = watching.value
        let rewindAllowed = TimeGrace.canRewind(watchSession)
        let tracks = rememberTrackPicks()
        let reporter = rememberRetained { PlaybackReporter(library: session.repository) }
        let conversions = rememberRetained { Conversions() }
        let loader = LoadPlayback(library: session.repository)
        return PlayerScene(
            graph: graph,
            navigator: navigator,
            opened: opened,
            session: session,
            active: graph.active,
            held: held,
            controller: controller,
            scan: scan,
            watching: watching,
            watchSession: watchSession,
            rewindAllowed: rewindAllowed,
            tracks: tracks,
            reporter: reporter,
            conversions: conversions,
            loader: loader,
        )
    }

    func followsWatchTime(_ scene: PlayerScene) {
        StartedEffect(0) {
            for await now in scene.session.watchClock.observeSession() {
                guard !Task.isCancelled else { return }
                scene.watching.value = now
            }
        }
    }

    /// Signed out under the player (the server rejected the token): there is nothing to play it
    /// with.
    func leavesWhenSignedOut(_ scene: PlayerScene) {
        StartedEffect(1) {
            for await now in signInManager.observeSignedIn() {
                guard !Task.isCancelled else { return }
                if now !== scene.graph { scene.navigator.back() }
            }
        }
    }

    func loadsOnce(_ scene: PlayerScene) {
        StartedOnceEffect {
            await load(
                scene.opened,
                loader: scene.loader,
                held: scene.held,
                tracks: scene.tracks,
                kind: scene.active.kind,
                server: scene.active.baseUrl,
            )
        }
    }
}
