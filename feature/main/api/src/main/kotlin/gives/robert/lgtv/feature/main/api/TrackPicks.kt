package gives.robert.lgtv.feature.main.api

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.api.Picks
import gives.robert.lgtv.data.library.api.choiceOf
import gives.robert.lgtv.data.library.api.defaultAudio
import gives.robert.lgtv.data.library.api.defaultSubtitle
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.presenter.rememberRetainedScope
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.ui.playback.PlaybackSetting
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/**
 * Which version, audio and subtitles a title plays with, for a presenter: [picks], [start] once the
 * title is loaded, then [pick] for each change. A change is remembered for the title, for next time.
 */
@Stable
class TrackPicks internal constructor(private val library: LibraryRepository, private val scope: CoroutineScope) {
    var picks: Picks by mutableStateOf(Picks(null, null, null))
        private set

    fun start(picks: Picks) {
        this.picks = picks
    }

    /** Picks [id] for [setting] on [item]. */
    fun pick(item: MediaItem, setting: PlaybackSetting, id: String?) {
        picks = picks.with(setting, id, item.versions)
        val choice = choiceOf(item.versions, picks.versionId, picks.audioId, picks.subtitleId)
        scope.launch { library.saveChoice(item.id, choice) }
    }
}

/** This screen's [TrackPicks], kept until it's popped. */
@Composable
fun rememberTrackPicks(library: LibraryRepository): TrackPicks {
    val scope = rememberRetainedScope()
    return rememberRetained { TrackPicks(library, scope) }
}

/** With [id] picked for [setting]: another version is another file, so it's back to that one's default tracks. */
private fun Picks.with(setting: PlaybackSetting, id: String?, versions: List<MediaVersion>): Picks = when (setting) {
    PlaybackSetting.Version -> versions.firstOrNull { it.id == id }
        ?.let { version -> Picks(version.id, version.defaultAudio()?.id, version.defaultSubtitle()?.id) } ?: this
    PlaybackSetting.Audio -> if (id == null) this else copy(audioId = id)
    PlaybackSetting.Subtitles -> copy(subtitleId = id)
}
