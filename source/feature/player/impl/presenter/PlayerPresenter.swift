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

/// The player: loads the item (title, versions and their tracks) and the ways the server can stream
/// the picked version. Keeps the picks (version, audio, subtitles, which stream); changing one asks
/// the server again. Playback itself is the video player's (the `PlaybackController`).
///
/// It also tells the server where playback is, for as long as the screen shows (see
/// `PlaybackReporter`), hides the controls, and keeps a timed account from moving on to an episode
/// it has no time for, or from going back once it's low on time (`TimeGrace.canRewind`).
@Instantiable
public struct PlayerPresenter: Presenter, Instantiable {
    @Forwarded let launch: PlayerLaunch
    @Received let signInManager: any SignInManager
    @Received let libraryProviders: any LibraryProviders
    /// Sends the "bad ending" reports.
    @Received let endingReportEmails: any EndingReportEmails
    let phrases: any LoadingPhrases
    let timings: PlayerTimings
    let statsMemory: StatsMemory

    public init(
        launch: PlayerLaunch,
        signInManager: any SignInManager,
        libraryProviders: any LibraryProviders,
        endingReportEmails: any EndingReportEmails,
        phrases: any LoadingPhrases = DefaultLoadingPhrases(),
        timings: PlayerTimings = PlayerTimings(),
        statsMemory: StatsMemory = .visit,
    ) {
        self.launch = launch
        self.signInManager = signInManager
        self.libraryProviders = libraryProviders
        self.endingReportEmails = endingReportEmails
        self.phrases = phrases
        self.timings = timings
        self.statsMemory = statsMemory
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<PlayerState, PlayerEvent> {
        // The session it was opened in: the player is that account's to the end.
        // In a box: a kept nil would be taken for "not made yet".
        let opened = rememberRetained { OpenedSession(graph: signInManager.signedIn) }
        guard let graph = opened.graph else {
            StartedEffect(0) { navigator.back() }
            return Screen(PlayerState(), rememberEventSink { (_: PlayerEvent) in })
        }
        return playing(graph, navigator: navigator)
    }

    @Composable
    private func playing(_ graph: SessionGraph, navigator: any Navigator) -> Screen<
        PlayerState, PlayerEvent
    > {
        let scene = rememberScene(graph, navigator: navigator)
        // In this order: it is the order the effects start in.
        followsWatchTime(scene)
        leavesWhenSignedOut(scene)
        loadsOnce(scene)
        holdsVideoPlayer(scene)
        playsPickedStream(scene)
        followsRewindRule(scene)
        reportsPosition(scene)
        asksAboutPicks(scene)
        clearsNotice(scene.held)
        hidesControls(scene.held)
        leavesAtEnd(scene)
        let eventSink = rememberEventSink { (event: PlayerEvent) in handle(event, scene) }
        return Screen(stateOf(scene), eventSink)
    }
}

func milliseconds(_ length: Duration) -> Int64 {
    length.components.seconds * 1000 + length.components.attoseconds / 1_000_000_000_000_000
}
