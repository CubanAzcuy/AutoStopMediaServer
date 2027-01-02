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

/// The ways to play `picks`, best first, and which one plays: the best, unless another was chosen.
/// `picks` are what these streams (and the tracks in them) play, which is behind what's picked
/// while the server is being asked again.
struct Streams: Hashable {
    var offered: [PlaybackStream] = []
    var selected = 0
    var picks = Picks(versionId: nil, audioId: nil, subtitleId: nil)

    var playing: PlaybackStream? { offered.indices.contains(selected) ? offered[selected] : nil }

    static func == (first: Streams, second: Streams) -> Bool {
        first.offered == second.offered && first.selected == second.selected
            && first.picks == second.picks
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(offered)
        hasher.combine(selected)
    }
}

/// New `picks` being asked about, after `setting` changed; `switched`: the file playing already
/// shows them.
struct Asking: Hashable {
    var picks: Picks
    var setting: PlaybackSetting
    var switched: Bool

    func hash(into hasher: inout Hasher) {
        hasher.combine(picks.versionId)
        hasher.combine(picks.audioId)
        hasher.combine(picks.subtitleId)
        hasher.combine(setting)
        hasher.combine(switched)
    }
}

/// The controls over the video; each key that wants them counts in `presses`, which restarts their
/// hiding.
struct Controls: Hashable {
    var shown = ControlsShown.hidden
    var presses = 0
}

struct OpenedSession {
    var graph: SessionGraph?
}

/// What the server answered: the title, why it can't play, the ways to play it and the episodes
/// around it.
struct Kept {
    var item: MediaItem?
    var error: String?
    var streams = Streams()
    var neighbours = Neighbours()
    /// What quality is chosen from (see `chooseQuality`).
    var wish = QualityWish.auto
    /// From opening to the server's answer, for the stats.
    var answerMs: Int?
    /// The quality steps taken by themselves and the retries after errors, for the stats.
    var steps: [String] = []
    /// Auto stepped down once for the server: a slow server is mostly slow at reading the film (a
    /// 4K HEVC decode, HDR made SDR, subtitles drawn in), which a smaller picture hardly changes,
    /// so it doesn't step again.
    var steppedForServer = false
    /// The best rung auto played before stepping down for the network: it steps back up as far as
    /// that, no further.
    var networkCeiling: Rung?
    /// The stream selected now is to be gone over to without a pause (a step back up): the one
    /// playing goes on until the new one is ready. Any other selection opens at once.
    var switchSmoothly = false
}

/// The values kept while the player is on the back stack.
struct PlayerKept {
    var kept: MutableState<Kept>
    /// Changed picks being asked about: a transcode bakes in the audio and subtitles, another
    /// version is another file.
    var asking: MutableState<Asking?>
    /// Played to the end: leaves in a moment, unless the playback panel is open.
    var ended: MutableState<Bool>
    var optionsOpen: MutableState<Bool>
    /// A mouse is moving: the controls stay up.
    var pointerHeld: MutableState<Bool>
    var statsOpen: MutableState<Bool>
    var notice: MutableState<String?>
    /// Playback failed with no other way to play it: why.
    var failure: MutableState<String?>
    var controls: MutableState<Controls>
    /// Where a new video player starts: where the route says, then where the last one was.
    var startMs: MutableState<Int64>
    /// Paused now; a new video player starts that way, as the last one was left.
    var paused: MutableState<Bool>
}

extension PlayerPresenter {
    func rememberKept(startingAt openedMs: Int64) -> PlayerKept {
        // Each in a statement of its own: what is kept is found by the statement that asks for it.
        let kept = rememberRetained { mutableStateOf(Kept()) }
        let asking = rememberRetained { mutableStateOf(Asking?.none) }
        let ended = rememberRetained { mutableStateOf(false) }
        let optionsOpen = rememberRetained { mutableStateOf(false) }
        let notice = rememberRetained { mutableStateOf(String?.none) }
        let failure = rememberRetained { mutableStateOf(String?.none) }
        let controls = rememberRetained { mutableStateOf(Controls()) }
        let startMs = rememberRetained { mutableStateOf(openedMs) }
        let paused = rememberRetained { mutableStateOf(false) }
        let pointerHeld = rememberRetained { mutableStateOf(false) }
        let statsOpen = rememberRetained { mutableStateOf(statsMemory.open) }
        return PlayerKept(
            kept: kept,
            asking: asking,
            ended: ended,
            optionsOpen: optionsOpen,
            pointerHeld: pointerHeld,
            statsOpen: statsOpen,
            notice: notice,
            failure: failure,
            controls: controls,
            startMs: startMs,
            paused: paused,
        )
    }
}
