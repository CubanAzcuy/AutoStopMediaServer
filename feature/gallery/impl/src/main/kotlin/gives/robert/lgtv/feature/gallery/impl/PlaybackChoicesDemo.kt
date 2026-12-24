package gives.robert.lgtv.feature.gallery.impl

import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import dev.chrisbanes.haze.HazeState
import gives.robert.lgtv.ui.glass.GlassCard
import gives.robert.lgtv.ui.playback.PlaybackChoices
import gives.robert.lgtv.ui.playback.PlaybackOptionsSheet
import gives.robert.lgtv.ui.playback.PlaybackSetting
import gives.robert.lgtv.ui.playback.PlaybackSummary
import gives.robert.lgtv.ui.playback.SamplePlaybackChoices

/** What will play, on a glass card; OK on a line opens its options, picking one updates the card. */
@Composable
internal fun BoxScope.PlaybackChoicesDemo(hazeState: HazeState) {
    // The demo plays the presenter: it keeps the picks and rebuilds the choices from them.
    var picks by remember { mutableStateOf(SamplePlaybackChoices.mapValues { it.value.selectedId }) }
    val choices: PlaybackChoices = SamplePlaybackChoices.mapValues { (setting, choice) ->
        choice.copy(selectedId = picks[setting])
    }
    var picking by remember { mutableStateOf<PlaybackSetting?>(null) }
    GlassCard(hazeState, Modifier.align(Alignment.Center).width(560.dp), contentPadding = 16.dp) {
        PlaybackSummary(choices, onOpen = { picking = it })
    }
    picking?.let { setting ->
        PlaybackOptionsSheet(setting, choices, onSelect = { id -> picks = picks + (setting to id) }, onDismiss = { picking = null })
    }
}
