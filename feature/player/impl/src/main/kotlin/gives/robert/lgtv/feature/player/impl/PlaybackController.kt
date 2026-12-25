package gives.robert.lgtv.feature.player.impl

import android.app.Application
import androidx.media3.common.Player
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.session.SessionScope
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow
import okhttp3.OkHttpClient

/**
 * Playback itself, for [PlayerPresenter]: the video player with its media session, and the tape
 * (rewind, fast forward). The presenter says what to play; this does it. Main thread only.
 */
interface PlaybackController : AutoCloseable {
    /** What the screen draws and drives (play, pause, seek, the clock). */
    val player: Player

    /** Rewinding or fast forwarding; null when playing normally. */
    val scan: StateFlow<TapeScan?>

    /**
     * Off: the media session (the remote's media keys, the TV, voice) can't go back to an earlier
     * position. The screen's own buttons don't go through it: the presenter checks those.
     */
    var rewindAllowed: Boolean

    /** The media session asked to go back while [rewindAllowed] was off. */
    val rewindRefused: Flow<Unit>

    /**
     * Plays [stream]: from [startMs] the first time, from where it was when switching streams. The
     * first time it can wait paused there ([startPaused]: it was paused when the screen stopped).
     * [subtitle]: a subtitle file to load with it; another one reloads the stream in place.
     */
    fun play(stream: PlaybackStream, startMs: Long, title: String, artworkUrl: String?, startPaused: Boolean, subtitle: SidecarSubtitle?)

    /** After an error: the same stream again, from where it stopped. */
    fun retry()

    fun tapePressed(direction: TapeDirection)
    fun playNormally()

    /** Makes one per player screen: it holds a video decoder, so it's closed when the screen goes. */
    fun interface Factory {
        fun create(): PlaybackController
    }
}

internal class VideoPlaybackController(private val video: VideoPlayer) : PlaybackController {
    private val scope = MainScope()
    private val deck = TapeDeck(video, scope)

    override val player: Player get() = video.player
    override val scan: StateFlow<TapeScan?> get() = deck.scan
    override var rewindAllowed: Boolean
        get() = video.sessionPlayer.rewindAllowed
        set(value) {
            video.sessionPlayer.rewindAllowed = value
        }
    override val rewindRefused: Flow<Unit> get() = video.sessionPlayer.rewindRefused

    override fun play(stream: PlaybackStream, startMs: Long, title: String, artworkUrl: String?, startPaused: Boolean, subtitle: SidecarSubtitle?) =
        video.play(stream, startMs, title, artworkUrl, startPaused, subtitle)
    override fun retry() = video.retry()
    override fun tapePressed(direction: TapeDirection) = deck.press(direction)
    override fun playNormally() = deck.playNormally()

    override fun close() {
        scope.cancel()
        video.release()
    }
}

@ContributesBinding(SessionScope::class)
@Inject
class VideoPlaybackControllerFactory(
    private val application: Application,
    /** The app's shared HTTP client: the video streams over it too. */
    private val okHttp: OkHttpClient,
) : PlaybackController.Factory {
    override fun create(): PlaybackController = VideoPlaybackController(VideoPlayer(application, okHttp))
}
