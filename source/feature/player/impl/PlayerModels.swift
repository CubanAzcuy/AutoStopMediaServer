import CorePresenter
import CoreUILogic
import FeaturePlayerApi
import SdkApi

/// The player. The screen shows one of: `nowPlaying` (ready to play), `error` (failed), or
/// `loadingMessage` (loading). The position and whether it plays are the video player's own (the
/// screen reads them), so nothing here changes while it plays.
public struct PlayerState: UiState {
    public var loadingMessage: LoadingMessage?
    public var error: String?
    public var nowPlaying: NowPlaying?
    /// `error` is playback failing part way: the same stream can be tried again.
    public var canRetry: Bool

    public init(
        loadingMessage: LoadingMessage? = nil,
        error: String? = nil,
        nowPlaying: NowPlaying? = nil,
        canRetry: Bool = false,
    ) {
        self.loadingMessage = loadingMessage
        self.error = error
        self.nowPlaying = nowPlaying
        self.canRetry = canRetry
    }
}

/// What a mouse does over the picture: `moving` shows the controls and holds them, `still` hides
/// them (not while paused or with the panel open), `gone` lets go of them, to hide after their
/// usual time.
public enum PointerState: Hashable, Sendable { case moving, still, gone }

/// What's over the video: nothing, the title and the time (while seeking), or those and the
/// buttons.
public enum ControlsShown: Int, Comparable, Hashable, Sendable {
    case hidden, timeline, all

    public static func < (first: ControlsShown, second: ControlsShown) -> Bool {
        first.rawValue < second.rawValue
    }
}

/// The video player, in a state: two are equal when they are the same one.
public struct PlayerHandle: Hashable, Sendable {
    public let controller: PlaybackController

    public init(_ controller: PlaybackController) { self.controller = controller }

    public static func == (first: PlayerHandle, second: PlayerHandle) -> Bool {
        first.controller === second.controller
    }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(controller)) }
}

/// What's playing, fixed once loaded: `title`, `picks` ("4K HDR10 (HEVC) · English (DTS 5.1) ·
/// Subtitles off"), and its length, `duration` ("2:10:00"). The position isn't here: the clock
/// reads it from the player, so only the clock redraws as it plays.
public struct NowPlaying: Hashable, Sendable {
    public var title: String
    public var picks: String
    public var duration: String?
    /// What the player plays: the URL and the headers to send with it (the token). Starts at
    /// `startMs`.
    public var stream: PlaybackStream
    public var startMs: Int64
    /// Its length in ms (for the timeline); nil if the server doesn't say.
    public var durationMs: Int64?
    /// Where each chapter starts, in ms, in order (for next / previous chapter).
    public var chapterStartsMs: [Int64]
    /// Every way the server can stream it, for the stream picker; the selected one is `stream`.
    public var streamOptions: [StreamOption]
    /// Version, audio and subtitles, for the player's settings panel.
    public var settings: PlaybackChoices
    /// Where the picked tracks are inside the file, for a directly played file (the server sends
    /// every track; the player picks): the audio track's place among the file's audio tracks, the
    /// subtitles' among its subtitle tracks (nil: not in the file, e.g. a separate file).
    public var audioPosition: Int?
    public var subtitlePosition: Int?
    /// What the server says of each of the file's audio tracks and of its subtitle tracks, in those
    /// places.
    public var fileAudio: [FileTrack] = []
    public var fileSubtitles: [FileTrack] = []
    /// Subtitles off: the player shows none.
    public var subtitlesOff: Bool
    /// The picked subtitles kept in their own file, added to a directly played stream; nil
    /// otherwise.
    public var sidecarSubtitle: SidecarSubtitle?
    /// There's an episode after (before) this one that may be played: next (previous) chapter plays
    /// it.
    public var hasNextEpisode = false
    public var hasPreviousEpisode = false
    /// Going back is allowed: off for a timed account that's low on time (the rewind and previous
    /// buttons go).
    public var rewindAllowed = true
    /// Rewinding or fast forwarding, like a tape (shown as "▶▶ 3×"); nil when playing normally.
    public var scan: TapeScan?
    /// What the sign shows while the video is waited for.
    public var waitMessage: LoadingMessage?
    /// The quality picked, and whether the stream playing is converted; nil: there is nothing to
    /// choose.
    public var quality: QualityShown?
    /// What the stats panel is made from; nil while it is closed.
    public var stats: StatsFacts?
    /// The video player (the presenter makes and closes it): the screen draws it and reads where it
    /// is.
    public var player: PlayerHandle
    /// It played to the end: the screen goes black with the controls up, then leaves.
    public var ended = false
    /// Said for a few seconds: a report saved ("Thanks: reported"), a pick that didn't work.
    public var notice: String?
    public var controls = ControlsShown.hidden
}

/// One way to stream it, as the picker shows it: `label` "Direct play", `detail` "MKV, as it is".
public struct QualityShown: Hashable, Sendable {
    public var wish: QualityWish
    /// "Direct", "Repackaged" or "Converted (why)".
    public var how: String

    public init(wish: QualityWish, how: String) {
        self.wish = wish
        self.how = how
    }
}

public struct StreamOption: Hashable, Sendable {
    public var label: String
    public var detail: String
    public var selected: Bool

    public init(label: String, detail: String, selected: Bool) {
        self.label = label
        self.detail = detail
        self.selected = selected
    }
}

public enum PlayerEvent: UiEvent {
    /// The stream picker's choice: the index in `NowPlaying.streamOptions`.
    case streamSelected(Int)
    /// A version, audio track or subtitles picked, by `id` (nil: subtitles off).
    case optionPicked(PlaybackSetting, String?)
    /// Plays the episode after this one.
    case nextEpisode
    /// Plays the episode before this one.
    case previousEpisode
    /// LEFT or RIGHT with the buttons hidden: a skip back or `forward`.
    case skip(forward: Bool)
    /// That arrow let go: the picture goes to exactly where the skips got to.
    case skipEnded
    /// The bar dragged or tapped (touch and mouse).
    case seekTo(Int64)
    /// A movie's previous / next chapter button.
    case previousChapter
    case nextChapter
    /// The play / pause button or key: stops the tape, starts again after the end, else pauses or
    /// plays.
    case playPause
    /// Rewind or fast forward pressed: the next speed that way (see `TapeScan.after`).
    case tapePressed(TapeDirection)
    /// The video player paused, or started playing again.
    case pausedChanged(Bool)
    /// It played to the end.
    case ended
    /// It's loading or playing (after the end: sought back, or played again).
    case replaying
    /// The stream failed with this error, and there's no other way to play it.
    case playbackFailed(String)
    /// OK on "Retry" after `playbackFailed`.
    case retry
    /// A key asked for these controls, or was pressed with them up: they stay a while longer.
    case showControls(ControlsShown)
    case hideControls
    /// The stream stalls, runs low or drops frames.
    case streamTrouble(StreamTrouble)
    /// The network has carried this many bits a second lately with nothing stalling.
    case streamRoom(Int)
    case qualityPicked(QualityWish)
    /// A mouse over the picture (a web page): while it moves the controls stay up.
    case pointer(PointerState)
    /// The playback panel opened or closed.
    case optionsShown(Bool)
    /// The stats panel opened or closed.
    case statsShown(Bool)
    /// "Report a bad ending", seen at this position (ms).
    case reportBadEnding(Int64)
}
