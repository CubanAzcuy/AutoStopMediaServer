/// Where playback is, for the server: it keeps the resume point (and marks the item watched near
/// the end) from these. Sent when playback starts, every few seconds and on pause / play while it
/// runs, and once when it stops.
///
/// - `versionId` / `audioId` / `subtitleId`: what's playing (ids from `MediaItem.versions`).
/// - `stream`: the stream being played (its method and the server's play session).
public struct PlaybackReport: Hashable, Sendable {
    public var itemId: String
    public var event: PlaybackEvent
    public var position: Duration
    public var duration: Duration?
    public var paused: Bool
    public var stream: PlaybackStream
    public var versionId: String?
    public var audioId: String?
    public var subtitleId: String?

    public init(
        itemId: String,
        event: PlaybackEvent,
        position: Duration,
        duration: Duration?,
        paused: Bool,
        stream: PlaybackStream,
        versionId: String?,
        audioId: String?,
        subtitleId: String?,
    ) {
        self.itemId = itemId
        self.event = event
        self.position = position
        self.duration = duration
        self.paused = paused
        self.stream = stream
        self.versionId = versionId
        self.audioId = audioId
        self.subtitleId = subtitleId
    }
}

/// Which moment of playback a `PlaybackReport` is.
public enum PlaybackEvent: Hashable, Sendable { case started, progress, stopped }
