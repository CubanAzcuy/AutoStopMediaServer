package gives.robert.lgtv.feature.player.impl

import android.app.ActivityManager
import android.content.Context
import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem as ExoMediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSourceBitmapLoader
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.session.CacheBitmapLoader
import androidx.media3.session.MediaSession
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.StreamFormat
import java.util.UUID
import okhttp3.Call

/**
 * One player screen's video player: ExoPlayer over the app's shared HTTP client ([http]), and a
 * media session for it, so the TV knows something's playing (the remote's and the TV's media
 * keys, "Hey Google, pause", the title and picture in Google TV's Now playing). Made and released
 * by the player's [PlaybackController]; the screen only draws [player] and its controls. Main thread only.
 */
@OptIn(UnstableApi::class)
internal class VideoPlayer(context: Context, http: Call.Factory) : Tape {

    companion object {
        /** What the bar's back / forward buttons move by. */
        private const val SKIP_MS = 10_000L

        /** Kept behind where it's playing, so rewinding over it doesn't fetch it again. It counts towards [bufferBytes]. */
        private const val BACK_BUFFER_MS = 30_000

        /** Fast forward this fast or faster plays no sound (like a tape). */
        private const val SILENT_FROM_SPEED = 3f

        /** The buffer's part of the app's memory. Media3's own limit is 144 MB, and a SHIELD gives an app 192 MB for everything. */
        private const val BUFFER_PART = 0.4

        private fun bufferBytes(context: Context): Int {
            val appMegabytes = context.getSystemService(ActivityManager::class.java).memoryClass
            return (appMegabytes * BUFFER_PART).toInt() * 1024 * 1024
        }
    }

    /** The server's identity headers go on every request (set per stream: see [play]). */
    private val source = OkHttpDataSource.Factory(http)

    private val exoPlayer: ExoPlayer = ExoPlayer.Builder(context)
        .setMediaSourceFactory(DefaultMediaSourceFactory(source))
        .setLoadControl(DefaultLoadControl.Builder().setBackBuffer(BACK_BUFFER_MS, true).setTargetBufferBytes(bufferBytes(context)).build())
        .setSeekBackIncrementMs(SKIP_MS)
        .setSeekForwardIncrementMs(SKIP_MS)
        // A film's sound: it takes audio focus, so it pauses when something else needs to be heard.
        .setAudioAttributes(
            AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(),
            /* handleAudioFocus = */ true,
        )
        .build()
        .apply { videoScalingMode = C.VIDEO_SCALING_MODE_SCALE_TO_FIT }

    /**
     * Set while the tape runs fast (rewind / fast forward): the remote's play / pause then calls
     * this instead (back to playing at 1×), like the bar's play button.
     */
    override var onPlayWhileScanning: (() -> Unit)?
        get() = sessionPlayer.onPlayWhileScanning
        set(value) {
            sessionPlayer.onPlayWhileScanning = value
        }

    /** What the media session drives (see [SessionPlayer]). */
    val sessionPlayer = SessionPlayer(exoPlayer)

    /** Its own id: two players may overlap for a moment (one episode to the next). */
    private val session: MediaSession = MediaSession.Builder(context, sessionPlayer)
        .setId("player-${UUID.randomUUID()}")
        // The artwork is fetched through the app's HTTP, which adds the server's sign-in header (its URL has no token).
        .setBitmapLoader(CacheBitmapLoader(DataSourceBitmapLoader.Builder(context).setDataSourceFactory(source).build()))
        .build()

    /** What the screen draws and controls. */
    val player: Player get() = exoPlayer

    /** The stream playing now (switching to another keeps the place). */
    private var playing: String? = null

    /** The subtitle file loaded with it, by [SidecarSubtitle.id]; null: none. */
    private var loadedSubtitle: String? = null

    /**
     * Plays [stream]: from [startMs] the first time (the resume point, a chapter), from where it
     * was when switching streams (e.g. falling back to the server's transcode). [startPaused] only
     * counts the first time. [title] and [artworkUrl] are what Now playing shows. HLS is marked as
     * HLS whatever the URL looks like.
     *
     * [subtitle] is a subtitle file to load with it: one not loaded yet reloads the same stream where
     * it is, playing or paused as it was. Without one, what's loaded stays (it's just not selected).
     */
    fun play(stream: PlaybackStream, startMs: Long, title: String, artworkUrl: String?, startPaused: Boolean, subtitle: SidecarSubtitle?) {
        val sameStream = stream.url == playing
        if (sameStream && (subtitle == null || subtitle.id == loadedSubtitle)) return
        playing = stream.url
        loadedSubtitle = subtitle?.id
        source.setDefaultRequestProperties(stream.headers)
        val first = exoPlayer.currentMediaItem == null
        val position = if (first) startMs else exoPlayer.currentPosition
        // The last stream's track picks don't carry over (subtitles turned off would stay off).
        exoPlayer.trackSelectionParameters = exoPlayer.trackSelectionParameters.buildUpon()
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
            .clearOverrides()
            .build()
        val metadata = MediaMetadata.Builder()
            .setTitle(title)
            .setArtworkUri(artworkUrl?.let(Uri::parse))
            .build()
        val item = ExoMediaItem.Builder()
            .setUri(stream.url)
            .setMimeType(if (stream.format == StreamFormat.HLS) MimeTypes.APPLICATION_M3U8 else null)
            .setMediaMetadata(metadata)
            .setSubtitleConfigurations(listOfNotNull(subtitle?.toConfiguration()))
            .build()
        exoPlayer.setMediaItem(item, position)
        exoPlayer.prepare()
        if (!sameStream) exoPlayer.playWhenReady = !(first && startPaused)
    }

    private fun SidecarSubtitle.toConfiguration() = ExoMediaItem.SubtitleConfiguration.Builder(Uri.parse(url))
        .setId(id)
        .setMimeType(mimeType)
        .setLanguage(language)
        .setLabel(label)
        .setSelectionFlags(C.SELECTION_FLAG_DEFAULT)
        .build()

    /** After an error: prepares the same stream again, from where it stopped. */
    fun retry() {
        exoPlayer.prepare()
        exoPlayer.playWhenReady = true
    }

    /** Fast forward: plays at [speed] times normal, silent from [SILENT_FROM_SPEED]. */
    override fun fastForward(speed: Float) {
        exoPlayer.setSeekParameters(SeekParameters.DEFAULT)
        exoPlayer.playbackParameters = PlaybackParameters(speed)
        exoPlayer.volume = if (speed >= SILENT_FROM_SPEED) 0f else 1f
        exoPlayer.playWhenReady = true
    }

    /** Ready to rewind: paused, silent, seeks landing on the nearest whole picture (quick). */
    override fun startRewind() {
        exoPlayer.playbackParameters = PlaybackParameters.DEFAULT
        exoPlayer.volume = 0f
        exoPlayer.playWhenReady = false
        exoPlayer.setSeekParameters(SeekParameters.CLOSEST_SYNC)
    }

    /** Where it is now, in ms. */
    override val positionMs: Long get() = exoPlayer.currentPosition

    /** Shows [positionMs] while rewinding. */
    override fun rewindTo(positionMs: Long) = exoPlayer.seekTo(positionMs.coerceAtLeast(0))

    /** Back to normal: 1×, sound on, exact seeks; playing unless [paused]. */
    override fun playNormally(paused: Boolean) {
        exoPlayer.setSeekParameters(SeekParameters.DEFAULT)
        exoPlayer.playbackParameters = PlaybackParameters.DEFAULT
        exoPlayer.volume = 1f
        exoPlayer.playWhenReady = !paused
    }

    fun release() {
        session.release()
        exoPlayer.release()
    }
}
