package gives.robert.lgtv.feature.moviedetails.impl.overview

import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.feature.moviedetails.impl.details.DetailsAction
import gives.robert.lgtv.feature.moviedetails.impl.details.DetailsButton
import gives.robert.lgtv.feature.moviedetails.impl.details.MovieItemInfo
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.ui.LoadingMessage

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
    /** A timed account's "Time's up" (blocks the page until OK); null otherwise. */
    val timeUp: EndReason? = null,
) : UiState

sealed interface TitleOverviewEvent : UiEvent {
    /** OK on a button: play, start over, or favourite. */
    data class ButtonClicked(val action: DetailsAction) : TitleOverviewEvent
    data class OverviewShown(val open: Boolean) : TitleOverviewEvent

    /** OK on "Time's up": the session ends. */
    data object TimeUpOk : TitleOverviewEvent
}
