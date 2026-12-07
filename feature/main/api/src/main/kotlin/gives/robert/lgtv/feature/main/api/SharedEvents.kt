package gives.robert.lgtv.feature.main.api

import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.sdk.api.library.MediaItem

/**
 * Events any screen under Main (Home, Movies, Shows, Search) can send, defined once here.
 *
 * Each tab's own events extend this, and the tab presenter is typed SharedEvents: its sink then
 * takes both the shared events and the tab's own (both are SharedEvents).
 *
 * ```
 * sealed interface HomeEvent : SharedEvents { … }          // Home's own events
 * class HomePresenter : StatefulPresenter<SharedEvents, HomeState, Internal>
 *
 * private val onMediaClick: (MediaItem) -> Unit = { sink(SharedEvents.MediaSelected(it)) }
 *
 * override suspend fun PresenterScope<Internal>.onEvent(event: SharedEvents) {
 *     when (event) {
 *         is SharedEvents.MediaSelected -> …                // shared
 *         is HomeEvent -> …                                  // Home's own
 *     }
 * }
 * ```
 *
 * Not sealed: a sealed interface can only be extended in its own module, and the tabs are in theirs.
 */
interface SharedEvents : UiEvent {
    /** A card was clicked: open that item. */
    data class MediaSelected(val media: MediaItem) : SharedEvents
}
