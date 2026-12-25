package gives.robert.lgtv.feature.player.impl

import androidx.annotation.OptIn
import androidx.media3.common.ForwardingPlayer
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.asSharedFlow

/**
 * What the media session drives (the remote's media keys, the TV, voice): [wrapped], except play /
 * pause while the tape runs fast, and going back while [rewindAllowed] is off.
 */
@OptIn(UnstableApi::class)
internal class SessionPlayer(private val wrapped: Player) : ForwardingPlayer(wrapped) {

    /** Set while the tape runs fast: play / pause then calls this instead. */
    var onPlayWhileScanning: (() -> Unit)? = null

    /** Off: a timed account low on time, which may only go forwards. */
    var rewindAllowed = true

    private val refused = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    /** Something asked to go back while [rewindAllowed] was off. */
    val rewindRefused: Flow<Unit> = refused.asSharedFlow()

    override fun play() = onPlayWhileScanning?.invoke() ?: super.play()

    override fun pause() = onPlayWhileScanning?.invoke() ?: super.pause()

    override fun seekBack() {
        if (rewindAllowed) super.seekBack() else refuse()
    }

    /** Restarts this one, or goes to the one before: both go back. */
    override fun seekToPrevious() {
        if (rewindAllowed) super.seekToPrevious() else refuse()
    }

    override fun seekToPreviousMediaItem() {
        if (rewindAllowed) super.seekToPreviousMediaItem() else refuse()
    }

    override fun seekTo(positionMs: Long) {
        if (mayMoveTo(positionMs)) super.seekTo(positionMs) else refuse()
    }

    override fun seekTo(mediaItemIndex: Int, positionMs: Long) {
        if (mayMoveTo(positionMs)) super.seekTo(mediaItemIndex, positionMs) else refuse()
    }

    /** The start (Media3 also does this for "play" after the end). */
    override fun seekToDefaultPosition() {
        if (mayMoveTo(0)) super.seekToDefaultPosition() else refuse()
    }

    override fun seekToDefaultPosition(mediaItemIndex: Int) {
        if (mayMoveTo(0)) super.seekToDefaultPosition(mediaItemIndex) else refuse()
    }

    /** [positionMs] may be Media3's "unset" (negative): the start. */
    private fun mayMoveTo(positionMs: Long): Boolean = rewindAllowed || positionMs >= wrapped.currentPosition

    private fun refuse() {
        refused.tryEmit(Unit)
    }
}
