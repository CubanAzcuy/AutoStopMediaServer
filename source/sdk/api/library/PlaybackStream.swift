/// One way to play an item: `url` to hand the player, with `headers` to send on every request (this
/// app's identity and the token, so the token isn't in the URL or the logs).
///
/// - `method`: what the server does to the file (nothing, repackage it, re-encode it).
/// - `format`: how the player loads it: a plain file or an HLS playlist (ExoPlayer needs to know:
///   HLS uses its HLS media source).
/// - `container`: the file's container ("mkv", "mp4"), or the HLS segments' ("mp4" = fMP4, "ts").
/// - `playSessionId`: the server's id for this playback, to report progress against (Jellyfin).
public struct PlaybackStream: Hashable, Sendable {
    public var method: PlayMethod
    public var format: StreamFormat
    public var url: String
    public var headers: [String: String]
    public var container: String?
    public var playSessionId: String?
    /// Everything in it encoded anew, for when the other stream doesn't play.
    public var converted = false
    /// A converted stream made smaller, for a server or a network that can't keep up: "1080p, 8
    /// Mbps".
    public var quality: String?
    /// The most lines such a smaller stream has (1080, 720, 480); nil for the others.
    public var height: Int?

    public init(
        method: PlayMethod,
        format: StreamFormat,
        url: String,
        headers: [String: String] = [:],
        container: String? = nil,
        playSessionId: String? = nil,
    ) {
        self.method = method
        self.format = format
        self.url = url
        self.headers = headers
        self.container = container
        self.playSessionId = playSessionId
    }
}

/// What the server does to the file.
public enum PlayMethod: Hashable, Sendable {
    /// Sent as it is: best quality, no server work. Needs this box to decode everything in it.
    case directPlay
    /// Repackaged (e.g. MKV into HLS), audio maybe converted; the video isn't re-encoded.
    case directStream
    /// Re-encoded by the server: plays anywhere, costs the server CPU and some quality.
    case transcode
}

/// How the player loads the stream.
public enum StreamFormat: Hashable, Sendable {
    /// One file, read as it downloads (seeking with HTTP ranges).
    case file
    /// An HLS playlist of short segments (what servers send when they repackage or transcode).
    case hls
}
