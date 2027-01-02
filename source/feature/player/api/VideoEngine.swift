/// What the player asks of whatever plays the video: the video library's engine in the app, a fake
/// in tests. All calls are for the main thread. Its reads are state: a composable that reads one is
/// composed again when it changes.
public protocol VideoEngine: AnyObject {
    /// Where it is, in ms. Before a source is ready: where it was asked to start.
    var positionMs: Int64 { get }
    /// How far it is loaded, in ms; 0 when it doesn't say.
    var bufferedMs: Int64 { get }
    /// A web page only: it waits for a click, paused to play at all, playing (muted) to sound.
    var needsTap: Bool { get }
    /// A web page only: what is wrong with how the stream plays; nil: nothing, or it doesn't say.
    var trouble: StreamTrouble? { get }
    /// A web page only: bits a second the network has carried lately with nothing stalling, room to
    /// ask for more; nil: not said.
    var roomBps: Int? { get }
    /// What the stream is doing, while `setStatsWatched` is on; nil where the player doesn't say.
    var stats: StreamStats? { get }
    /// Whether the stats are read now. Off, nothing is polled for them.
    func setStatsWatched(_ on: Bool)
    var status: VideoStatus { get }
    /// False once paused (by the app, or by the system: a call, pulled headphones), true once
    /// playing or asked to.
    var playWhenReady: Bool { get }
    /// The tracks in what is playing; empty until it knows.
    var tracks: [VideoEngineTrack] { get }
    /// The text of the subtitles to show now; empty for none.
    var subtitleText: String { get }
    /// Stops what is playing and starts `source`, playing.
    func open(_ source: VideoSource)
    /// Goes over to `source` where the video is, without a pause where the player can (a web page
    /// loads it out of sight first); elsewhere it opens it.
    func switchTo(_ source: VideoSource)
    func play()
    func pause()
    /// `exact` false: to a keyframe nearby, which shows sooner, for winding.
    func seek(toMs: Int64, exact: Bool)
    /// 1 is normal.
    func setSpeed(_ speed: Float)
    func setMuted(_ muted: Bool)
    /// Whether the system's keys and "now playing" may go back in the video, from now on.
    func setSessionGoesBack(_ on: Bool)
    func selectAudio(_ trackId: String)
    /// Nil: no subtitles.
    func selectSubtitle(_ trackId: String?)
    /// Lets go of the decoders. The engine can't be used after it.
    func release()
}

extension VideoEngine {
    public var bufferedMs: Int64 { 0 }
    public var needsTap: Bool { false }
    public var trouble: StreamTrouble? { nil }
    public var roomBps: Int? { nil }
    public func switchTo(_ source: VideoSource) { open(source) }
    public var stats: StreamStats? { nil }
    public func setStatsWatched(_ on: Bool) {}
}

/// Makes one engine for each showing of the player: it holds a video decoder.
public protocol VideoEngineFactory: AnyObject, Sendable {
    func makeEngine(options: VideoEngineOptions) -> any VideoEngine
    /// Whether picture subtitles (PGS, DVD, DVB) in a file played as it is are seen; false: the
    /// server has to put them in the video.
    var drawsPictureSubtitles: Bool { get }
    /// Whether a PGS track can be loaded as a file beside the video (`SidecarSubtitle`) and drawn
    /// over it, where the player doesn't see the ones inside.
    var drawsPgsFiles: Bool { get }
    /// Whether the login goes with a file played as it is; false (a web page): such a file is
    /// offered only where the server gives it without one (Jellyfin does) and says this browser
    /// plays it, and a subtitle file is loaded beside the server's stream too.
    var sendsLoginWithFiles: Bool { get }
    /// Whether another sound track can be picked in a file that is playing; false: the server is
    /// asked again.
    var switchesFileSound: Bool { get }
    /// What is shown when the video's server can't be reached.
    var unansweredText: String { get }
    /// The quality picked for a server, as `saveQuality` kept it on this device.
    func savedQuality(server: String) -> String?
    func saveQuality(_ code: String, server: String)
    /// Whether the player goes on while the app is hidden: true in a web page and a Mac window,
    /// which stay open behind others; false in a phone or TV app sent to the background, which
    /// closes its player then.
    var keepsPlayingWhileHidden: Bool { get }
}

extension VideoEngineFactory {
    public var drawsPictureSubtitles: Bool { true }
    public var drawsPgsFiles: Bool { false }
    public var sendsLoginWithFiles: Bool { true }
    public var switchesFileSound: Bool { true }
    public var unansweredText: String { "The server stopped answering" }
    public func savedQuality(server: String) -> String? { nil }
    public func saveQuality(_ code: String, server: String) {}
    public var keepsPlayingWhileHidden: Bool { false }
}

/// What the player asks of an engine when one is made.
public struct VideoEngineOptions: Hashable, Sendable {
    /// The system's media keys, voice and "now playing" drive the player directly, past the app's
    /// own rules.
    public var mediaSession: Bool
    /// False: nothing outside the app goes back in the video.
    public var sessionGoesBack: Bool

    public init(mediaSession: Bool = true, sessionGoesBack: Bool = true) {
        self.mediaSession = mediaSession
        self.sessionGoesBack = sessionGoesBack
    }
}

/// What to play: `url` with the `headers` to send on every request (they carry the token, so it is
/// in no address).
public struct VideoSource: Equatable, Sendable {
    public var url: String
    public var headers: [String: String]
    public var startPositionMs: Int64
    public var title: String
    public var isHls: Bool
    public var subtitle: SidecarSubtitle?

    public init(
        url: String,
        headers: [String: String],
        startPositionMs: Int64,
        title: String,
        isHls: Bool,
        subtitle: SidecarSubtitle?,
    ) {
        self.url = url
        self.headers = headers
        self.startPositionMs = startPositionMs
        self.title = title
        self.isHls = isHls
        self.subtitle = subtitle
    }
}

/// A subtitle file the player loads next to the video. `id` tells its track apart from those in the
/// file.
public struct SidecarSubtitle: Hashable, Sendable {
    /// What every `id` starts with.
    public static let idPrefix = "sidecar-"

    public var id: String
    public var url: String
    public var mimeType: String
    public var language: String?
    public var label: String?

    public init(id: String, url: String, mimeType: String, language: String?, label: String?) {
        self.id = id
        self.url = url
        self.mimeType = mimeType
        self.language = language
        self.label = label
    }
}

/// It stalls or runs low for want of the network or of the server, or the device drops frames.
public enum StreamTrouble: Hashable, Sendable { case network, server, frames }

public struct StreamStats: Hashable, Sendable {
    public var width, height, bitrate: Int
    /// How fast it arrives against how fast it plays; 0 while unknown.
    public var speed: Double
    /// Everything from here on is nil where the player doesn't say.
    public var frames, droppedFrames: Int?
    public var loadedSeconds: Double?
    /// "hardware", "software", a decoder's name, or the name and which of the two.
    public var decoder: String?
    public var framesPerSecond: Double?
    public var loadErrors: Int?
    /// The player's own guess that it will go on without stopping.
    public var keepsUp: Bool?
    public var videoCodec, audioCodec: String?
    /// The last segment: how long for its first byte, and then for the rest.
    public var waitMs, loadMs: Int?
    /// Bits a second while segments were arriving.
    public var arrivalBitrate: Int?
    /// The stream's playlists and segments being asked for.
    public var openRequests: Int?
    /// From the source being opened to knowing what it is, and from then to the first picture.
    public var loadingMs, firstPictureMs: Int?
    /// Screen pixels to a point.
    public var pixelRatio: Double?
    /// The pauses for want of data, in order.
    public var pauses: [StreamPause]?

    public init(
        width: Int = 0,
        height: Int = 0,
        bitrate: Int = 0,
        speed: Double = 0,
        frames: Int? = nil,
        droppedFrames: Int? = nil,
        loadedSeconds: Double? = nil,
    ) {
        self.width = width
        self.height = height
        self.bitrate = bitrate
        self.speed = speed
        self.frames = frames
        self.droppedFrames = droppedFrames
        self.loadedSeconds = loadedSeconds
    }
}

/// Playback stopped by itself: where in the video, for how long (nil: it still is), how much was
/// loaded ahead a few seconds before, and what it waited for.
public struct StreamPause: Hashable, Sendable {
    /// `data`: the next part hadn't arrived, and the player can't tell whether the server or the
    /// network was slow.
    public enum Cause: String, Hashable, Sendable { case server, network, decoder, data }

    public var atSeconds: Double
    public var lengthMs: Int?
    public var aheadBeforeSeconds: Double
    public var waitedFor: Cause

    public init(atSeconds: Double, lengthMs: Int?, aheadBeforeSeconds: Double, waitedFor: Cause) {
        self.atSeconds = atSeconds
        self.lengthMs = lengthMs
        self.aheadBeforeSeconds = aheadBeforeSeconds
        self.waitedFor = waitedFor
    }
}

/// Where playback stands.
public enum VideoStatus: Hashable, Sendable {
    case idle, buffering, playing, paused, ended
    /// Why: the player's error code ("ERROR_CODE_IO_BAD_HTTP_STATUS") or its words. Never shown or
    /// logged as it is: it may name the server.
    case failed(String)
}

public struct VideoEngineTrack: Hashable, Sendable {
    public enum Kind: Hashable, Sendable { case video, audio, subtitle }

    public var id: String
    public var kind: Kind
    public var label: String
    /// As the player says it ("en", "eng"); empty when it doesn't.
    public var language: String
    public var isSelected: Bool
    /// FFmpeg's name for the format ("eac3", "hdmv_pgs_subtitle"); empty when the player doesn't
    /// say.
    public var codec: String
    /// 0 when it isn't known.
    public var channels: Int
    /// What the file says of it. On Android only Matroska files are asked.
    public var isDefault: Bool
    public var isForced: Bool
    /// The track's number in its file; empty when it isn't known.
    public var fileID: String
    /// From a subtitle file of its own.
    public var isExternal: Bool

    public init(
        id: String,
        kind: Kind,
        label: String,
        isSelected: Bool,
        language: String = "",
        codec: String = "",
        channels: Int = 0,
        isDefault: Bool = false,
        isForced: Bool = false,
        fileID: String = "",
        isExternal: Bool = false,
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.isSelected = isSelected
        self.language = language
        self.codec = codec
        self.channels = channels
        self.isDefault = isDefault
        self.isForced = isForced
        self.fileID = fileID
        self.isExternal = isExternal
    }
}
