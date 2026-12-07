package gives.robert.lgtv.feature.player.impl

import android.util.Log
import androidx.annotation.OptIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi

private const val TAG = "FallBackWhenUnplayable"

/**
 * Moves to the next of [streamOptions] (after the selected one) when the playing stream fails,
 * or when it has audio but none this box can play (no decoder, and the output can't take it as
 * it is: DTS or TrueHD to Bluetooth). The last option has nowhere to go: it stays (and errors).
 */
@OptIn(UnstableApi::class)
@Composable
fun FallBackWhenUnplayable(player: Player, streamOptions: List<StreamOption>, onStreamSelected: (Int) -> Unit) {
    val options by rememberUpdatedState(streamOptions)
    val select by rememberUpdatedState(onStreamSelected)
    DisposableEffect(player) {
        fun fallBack(why: String) {
            val next = options.indexOfFirst { option -> option.selected } + 1
            if (next in 1 until options.size) {
                Log.w(TAG, "$why: trying ${options[next].label}")
                select(next)
            }
        }
        val listener = object : Player.Listener {
            override fun onPlayerError(error: PlaybackException) = fallBack("playback failed (${error.errorCodeName})")

            override fun onTracksChanged(tracks: Tracks) {
                val audio = tracks.groups.filter { group -> group.type == C.TRACK_TYPE_AUDIO }
                if (audio.isNotEmpty() && audio.none { group -> group.isSupported }) fallBack("no audio track plays here")
            }
        }
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
}
