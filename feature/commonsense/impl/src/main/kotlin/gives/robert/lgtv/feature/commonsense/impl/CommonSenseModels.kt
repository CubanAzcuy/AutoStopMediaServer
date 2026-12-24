package gives.robert.lgtv.feature.commonsense.impl

import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.ui.shelf.LetterIndex

/**
 * The Common Sense page: a sync (its line's second line, [syncDetail]: how far it's got), the titles it [couldNotFind], then
 * [allTitles]. OK on any title opens [titleSheet] (link its review, set its age yourself), then
 * [linkSheet] or [agePicker]. [notice]: what just happened ("Looking up Heat…").
 */
data class CommonSenseState(
    val loading: Boolean = true,
    val syncDetail: String? = null,
    /** What's typed in the search field. */
    val query: String = "",
    /** Which kinds are listed. */
    val kind: TitleKind = TitleKind.All,
    val couldNotFind: List<TitleLine> = emptyList(),
    val allTitles: List<TitleLine> = emptyList(),
    /** Where each letter starts in [allTitles] (the A–Z rail). */
    val letters: LetterIndex = emptyMap(),
    val titleSheet: TitleSheet? = null,
    val linkSheet: LinkSheet? = null,
    val agePicker: OwnAgePicker? = null,
    val notice: String? = null,
) : UiState

/**
 * One title: [title], a second line ([detail]: year, kind, where it stands), the badge's [age]
 * (your own when [isOwnAge], shown in red; else Common Sense's).
 */
data class TitleLine(val itemId: String, val title: String, val detail: String, val age: Int?, val isOwnAge: Boolean)

/** What can be done for [title]: [summary] (the age in use, and where it's from), then [actions]. */
data class TitleSheet(val title: String, val summary: String, val actions: List<SheetAction>)

/** One thing to do: [label], and what OK sends ([onOk]). */
data class SheetAction(val label: String, val onOk: CommonSenseEvent)

/** Setting [title]'s age by hand: [ages] to pick from, [selected] (the one set now, if any). */
data class OwnAgePicker(val title: String, val ages: List<Int>, val selected: Int?)

/** Linking [title]'s review by hand: [address] (starts as the current or likeliest page), [notice] (why it won't do). */
data class LinkSheet(
    val title: String,
    val address: String,
    val notice: String?,
)

sealed interface CommonSenseEvent : UiEvent {
    data object SyncClicked : CommonSenseEvent
    data class QueryChanged(val query: String) : CommonSenseEvent
    data class KindPicked(val kind: TitleKind) : CommonSenseEvent
    data class TitleClicked(val itemId: String) : CommonSenseEvent
    data object LinkReviewClicked : CommonSenseEvent
    data object SetAgeClicked : CommonSenseEvent
    data object ClearAgeClicked : CommonSenseEvent
    data class AgePicked(val age: Int) : CommonSenseEvent
    data class AddressChanged(val address: String) : CommonSenseEvent
    data object LookUpClicked : CommonSenseEvent
    data object SheetClosed : CommonSenseEvent
    data object BackPressed : CommonSenseEvent
}

/** Which titles are listed. */
enum class TitleKind(val label: String) { All("All"), Movies("Movies"), Shows("Shows") }
