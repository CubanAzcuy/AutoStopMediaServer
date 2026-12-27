/// What the player asks of whatever plays the video: the video library's engine in the app, a fake in tests. All calls are for the main
/// thread. Its reads are state: a composable that reads one is composed again when it changes.
public protocol VideoEngine: AnyObject {
    /// Where it is, in ms. Before a source is ready: where it was asked to start.
    var positionMs: Int64 { get }
    var status: VideoStatus { get }
    /// False once paused (by the app, or by the system: a call, pulled headphones), true once playing or asked to.
    var playWhenReady: Bool { get }
    /// The tracks in what is playing; empty until it knows.
    var tracks: [VideoEngineTrack] { get }
    /// The text of the subtitles to show now; empty for none.
    var subtitleText: String { get }
    /// Stops what is playing and starts `source`, playing.
    func open(_ source: VideoSource)
    func play()
    func pause()
    func seek(toMs: Int64)
    /// 1 is normal.
    func setSpeed(_ speed: Float)
    func setMuted(_ muted: Bool)
    func selectAudio(_ trackId: String)
    /// Nil: no subtitles.
    func selectSubtitle(_ trackId: String?)
    /// Lets go of the decoders. The engine can't be used after it.
    func release()
}

/// Makes one engine for each showing of the player: it holds a video decoder.
public protocol VideoEngineFactory: AnyObject, Sendable {
    /// `mediaSession`: the system's media keys, voice and "now playing" drive the player directly, past the app's own rules.
    func makeEngine(mediaSession: Bool) -> any VideoEngine
}

/// What to play: `url` with the `headers` to send on every request (they carry the token, so it is in no address).
public struct VideoSource: Equatable, Sendable {
    public var url: String
    public var headers: [String: String]
    public var startPositionMs: Int64
    public var title: String
    public var isHls: Bool
    public var subtitle: SidecarSubtitle?

    public init(url: String, headers: [String: String], startPositionMs: Int64, title: String, isHls: Bool, subtitle: SidecarSubtitle?) {
        self.url = url
        self.headers = headers
        self.startPositionMs = startPositionMs
        self.title = title
        self.isHls = isHls
        self.subtitle = subtitle
    }
}

/// A subtitle file the player loads next to the video. `id` tells its track apart from those in the file.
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

/// Where playback stands.
public enum VideoStatus: Hashable, Sendable {
    case idle, buffering, playing, paused, ended
    /// Why: the player's error code ("ERROR_CODE_IO_BAD_HTTP_STATUS") or its words. Never shown or logged as it is: it may name the server.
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

    public init(id: String, kind: Kind, label: String, isSelected: Bool, language: String = "") {
        self.id = id
        self.kind = kind
        self.label = label
        self.isSelected = isSelected
        self.language = language
    }
}
