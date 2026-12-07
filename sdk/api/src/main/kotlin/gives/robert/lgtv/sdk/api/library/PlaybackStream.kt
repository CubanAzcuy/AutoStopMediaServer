package gives.robert.lgtv.sdk.api.library

/**
 * One way to play an item: [url] to hand the player, with [headers] to send on every request
 * (this app's identity and the token, so the token isn't in the URL or the logs).
 *
 * - [method]: what the server does to the file (nothing, repackage it, re-encode it).
 * - [format]: how the player loads it: a plain file or an HLS playlist (ExoPlayer needs to know:
 *   HLS uses its HLS media source).
 * - [container]: the file's container ("mkv", "mp4"), or the HLS segments' ("mp4" = fMP4, "ts").
 * - [playSessionId]: the server's id for this playback, to report progress against (Jellyfin).
 */
data class PlaybackStream(
    val method: PlayMethod,
    val format: StreamFormat,
    val url: String,
    val headers: Map<String, String> = emptyMap(),
    val container: String? = null,
    val playSessionId: String? = null,
)

/** What the server does to the file. */
enum class PlayMethod {
    /** Sent as it is: best quality, no server work. Needs this box to decode everything in it. */
    DIRECT_PLAY,

    /** Repackaged (e.g. MKV into HLS), audio maybe converted; the video isn't re-encoded. */
    DIRECT_STREAM,

    /** Re-encoded by the server: plays anywhere, costs the server CPU and some quality. */
    TRANSCODE,
}

/** How the player loads the stream. */
enum class StreamFormat {
    /** One file, read as it downloads (seeking with HTTP ranges). */
    FILE,

    /** An HLS playlist of short segments (what servers send when they repackage or transcode). */
    HLS,
}
