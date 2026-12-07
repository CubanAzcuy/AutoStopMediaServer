package gives.robert.lgtv.feature.moviedetails.impl.overview

import gives.robert.lgtv.ui.glass.TimeUpNotice
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.ui.LoadingMessage
import gives.robert.lgtv.feature.moviedetails.impl.details.DetailsButton
import gives.robert.lgtv.feature.moviedetails.impl.details.MovieItemInfo

/**
 * The overview: one of [info] (loaded), [error] (failed) or [loadingMessage] (loading). Then the
 * age badge ([review], [ownAge]), [buttons], and the whole description when [overviewOpen].
 */
data class TitleOverviewState(
    val loadingMessage: LoadingMessage? = null,
    val error: String? = null,
    val info: MovieItemInfo? = null,
    val review: CommonSenseReview? = null,
    val ownAge: Int? = null,
    val buttons: List<DetailsButton> = emptyList(),
    /** A timed account's time left ("42 min left"), or why the title can't play now. */
    val timeNote: String? = null,
    val overviewOpen: Boolean = false,
    val onCloseOverview: () -> Unit = {},
    /** A timed account's "Time's up" (blocks the page until OK); null otherwise. */
    val timeUp: TimeUpNotice? = null,
) : UiState

sealed interface TitleOverviewEvent : UiEvent {
    data class Play(val fromStart: Boolean) : TitleOverviewEvent
    data object FavoriteToggled : TitleOverviewEvent
    data class OverviewShown(val open: Boolean) : TitleOverviewEvent

    /** OK on "Time's up": the session ends. */
    data object TimeUpOk : TitleOverviewEvent
}
