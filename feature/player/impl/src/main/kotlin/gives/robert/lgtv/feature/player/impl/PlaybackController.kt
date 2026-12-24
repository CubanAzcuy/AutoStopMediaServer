package gives.robert.lgtv.feature.player.impl

import android.app.Application
import androidx.media3.common.Player
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.session.SessionScope
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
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

    /** Plays [stream]: from [startMs] the first time, from where it was when switching streams. */
    fun play(stream: PlaybackStream, startMs: Long, title: String, artworkUrl: String?)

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

    override fun play(stream: PlaybackStream, startMs: Long, title: String, artworkUrl: String?) = video.play(stream, startMs, title, artworkUrl)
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
