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
 * it is: DTS or TrueHD to Bluetooth). The last option has nowhere to go: a failure of it is told
 * to [onFailed] (Media3's error code).
 */
@OptIn(UnstableApi::class)
@Composable
fun FallBackWhenUnplayable(player: Player, streamOptions: List<StreamOption>, onStreamSelected: (Int) -> Unit, onFailed: (Int) -> Unit) {
    val options by rememberUpdatedState(streamOptions)
    val select by rememberUpdatedState(onStreamSelected)
    val failed by rememberUpdatedState(onFailed)
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onPlayerError(error: PlaybackException) {
                if (!selectNext(options, "playback failed (${error.errorCodeName})", select)) failed(error.errorCode)
            }

            override fun onTracksChanged(tracks: Tracks) {
                val audio = tracks.groups.filter { group -> group.type == C.TRACK_TYPE_AUDIO }
                if (audio.isNotEmpty() && audio.none { group -> group.isSupported }) selectNext(options, "no audio track plays here", select)
            }
        }
        player.addListener(listener)
        onDispose { player.removeListener(listener) }
    }
}

/** Picks the option after the selected one; false when there's none left. */
private fun selectNext(options: List<StreamOption>, why: String, onStreamSelected: (Int) -> Unit): Boolean {
    val next = options.indexOfFirst { option -> option.selected } + 1
    if (next !in 1 until options.size) return false
    Log.w(TAG, "$why: trying ${options[next].label}")
    onStreamSelected(next)
    return true
}
