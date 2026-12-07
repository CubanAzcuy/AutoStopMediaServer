package gives.robert.lgtv.feature.music.impl

import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState

data class MusicState(val title: String = "Music", val opened: Boolean = false) : UiState

/** The tab's events. None yet: Settings is in Main's bar. */
sealed interface MusicEvent : UiEvent
