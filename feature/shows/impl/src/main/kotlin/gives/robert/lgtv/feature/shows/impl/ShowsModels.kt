package gives.robert.lgtv.feature.shows.impl

import gives.robert.lgtv.feature.main.api.SharedEvents
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.ui.LoadingMessage
import gives.robert.lgtv.ui.shelf.InteractiveMediaItem
import gives.robert.lgtv.ui.shelf.LetterIndex

/**
 * The Shows tab: every one of the user's shows, A–Z, as VHS spines. [items]: null until loaded.
 * [letters]: where each letter of the A–Z rail starts in [items].
 * [loadingMessage]: what the loading board says while loading. [error]: why it failed, if it did.
 */
data class ShowsState(
    val loadingMessage: LoadingMessage? = null,
    val error: String? = null,
    val items: List<InteractiveMediaItem>? = null,
    val letters: LetterIndex = emptyMap(),
) : UiState

/** The Shows tab's own events, on top of the [SharedEvents] every tab under Main has. None yet. */
sealed interface ShowsEvent : SharedEvents
