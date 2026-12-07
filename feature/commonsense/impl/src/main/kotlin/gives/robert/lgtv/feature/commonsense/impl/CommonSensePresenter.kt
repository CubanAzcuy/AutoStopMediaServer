package gives.robert.lgtv.feature.commonsense.impl

import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.commonsense.api.CommonSenseRatings
import gives.robert.lgtv.commonsense.api.CommonSenseSync
import gives.robert.lgtv.commonsense.api.RatedTitle
import gives.robert.lgtv.commonsense.api.RatingState
import gives.robert.lgtv.commonsense.api.SyncProgress
import gives.robert.lgtv.commonsense.api.commonSenseReviewUrl
import gives.robert.lgtv.commonsense.api.isCommonSenseReviewUrl
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.sdk.api.library.officialRatingAge
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.shelf.letterIndexOf
import java.text.Normalizer

/**
 * Common Sense for the owner's library: Sync now (in the background, following its progress), the
 * titles a sync couldn't find, and every title. Picking any title offers:
 * - its review's address, read in the background (taken whatever its year): the fix for a title
 *   that wasn't found, or was matched to the wrong review;
 * - an age of your own, when you disagree (it wins over Common Sense and the rating), or going
 *   back to theirs.
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(CommonSensePresenter::class)
@Inject
class CommonSensePresenter(
    private val sync: CommonSenseSync,
    private val ratings: CommonSenseRatings,
) : StatefulPresenter<CommonSenseEvent, CommonSenseState, CommonSensePresenter.Internal>(Internal()) {

    data class Internal(
        val loading: Boolean = true,
        val titles: List<RatedTitle> = emptyList(),
        val progress: SyncProgress = SyncProgress.Idle,
        /** The search text and the kind filter: only matching titles are listed. */
        val query: String = "",
        val kind: TitleKind = TitleKind.All,
        /** The sheet open for a title; null: none. */
        val sheet: Sheet? = null,
        val notice: String? = null,
    )

    /** Which sheet is open for [itemId]. */
    sealed interface Sheet {
        val itemId: String

        data class Actions(override val itemId: String) : Sheet
        data class Address(override val itemId: String, val address: String, val notice: String? = null) : Sheet
        data class Age(override val itemId: String) : Sheet
    }

    companion object {
        /** The ages that can be set by hand. */
        private val OWN_AGES = (2..18).toList()

        /** Accent marks, once split off their letters (so "Amelie" finds "Amélie"). */
        private val ACCENTS = Regex("\\p{Mn}+")
    }

    private enum class Work { Titles, Progress }

    // ── Callbacks ──────────────────────────────────────────────────────────────────────────────────

    private val onSync: () -> Unit = { sink(CommonSenseEvent.SyncClicked) }
    private val onQueryChange: (String) -> Unit = { query -> sink(CommonSenseEvent.QueryChanged(query)) }
    private val kindCallbacks: Map<TitleKind, () -> Unit> = TitleKind.entries.associateWith { kind -> { sink(CommonSenseEvent.KindPicked(kind)) } }
    private val onAddressChange: (String) -> Unit = { address -> sink(CommonSenseEvent.AddressChanged(address)) }
    private val onLookUp: () -> Unit = { sink(CommonSenseEvent.LookUpClicked) }
    private val onSheetClose: () -> Unit = { sink(CommonSenseEvent.SheetClosed) }
    private val onLinkReview: () -> Unit = { sink(CommonSenseEvent.LinkReviewClicked) }
    private val onSetAge: () -> Unit = { sink(CommonSenseEvent.SetAgeClicked) }
    private val onClearAge: () -> Unit = { sink(CommonSenseEvent.ClearAgeClicked) }
    private val onAgePick: (Int) -> Unit = { age -> sink(CommonSenseEvent.AgePicked(age)) }
    private val onBack: () -> Unit = { sink(CommonSenseEvent.BackPressed) }

    /** One callback per title, made once per title (by id). */
    private val titleCallbacks = mutableMapOf<String, () -> Unit>()

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onStart() {
        launch(Work.Titles) {
            ratings.library().collect { titles -> updateInternal { copy(loading = false, titles = titles) } }
        }
        launch(Work.Progress) {
            sync.progress.collect { progress -> updateInternal { copy(progress = progress) } }
        }
    }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: CommonSenseEvent) {
        when (event) {
            CommonSenseEvent.SyncClicked -> sync.start()
            is CommonSenseEvent.QueryChanged -> updateInternal { copy(query = event.query) }
            is CommonSenseEvent.KindPicked -> updateInternal { copy(kind = event.kind) }
            is CommonSenseEvent.TitleClicked -> updateInternal { copy(sheet = Sheet.Actions(event.itemId)) }
            CommonSenseEvent.LinkReviewClicked -> linkReview()
            CommonSenseEvent.SetAgeClicked -> internalState.sheet?.let { open -> updateInternal { copy(sheet = Sheet.Age(open.itemId)) } }
            CommonSenseEvent.ClearAgeClicked -> setOwnAge(null)
            is CommonSenseEvent.AgePicked -> setOwnAge(event.age)
            is CommonSenseEvent.AddressChanged -> updateInternal {
                copy(sheet = (sheet as? Sheet.Address)?.copy(address = event.address, notice = null) ?: sheet)
            }
            CommonSenseEvent.LookUpClicked -> lookUp()
            CommonSenseEvent.SheetClosed -> updateInternal { copy(sheet = null) }
            CommonSenseEvent.BackPressed -> navigator.back()
        }
    }

    // ── Handlers ───────────────────────────────────────────────────────────────────────────────────

    /** Opens the address sheet: the review it's linked to, or the likeliest page. */
    private suspend fun PresenterScope<Internal>.linkReview() {
        val itemId = internalState.sheet?.itemId ?: return
        val title = internalState.titles.firstOrNull { it.itemId == itemId } ?: return
        val address = title.reviewUrl ?: commonSenseReviewUrl(title.title, show = title.isShow)
        updateInternal { copy(sheet = Sheet.Address(itemId, address)) }
    }

    /** Sets (or, with null, clears) the title's own age, and closes the sheet. */
    private suspend fun PresenterScope<Internal>.setOwnAge(age: Int?) {
        val itemId = internalState.sheet?.itemId ?: return
        ratings.setOwnAge(itemId, age)
        val name = internalState.titles.firstOrNull { it.itemId == itemId }?.title ?: "It"
        updateInternal { copy(sheet = null, notice = if (age == null) "$name uses Common Sense's age again" else "$name is set to $age+") }
    }

    /** Sends a review address to be read in the background; anything else says what's wanted. */
    private suspend fun PresenterScope<Internal>.lookUp() {
        val linking = internalState.sheet as? Sheet.Address ?: return
        val address = linking.address.trim()
        if (!isCommonSenseReviewUrl(address)) {
            updateInternal { copy(sheet = linking.copy(notice = "That isn't a review page: it looks like commonsensemedia.org/movie-reviews/…")) }
            return
        }
        sync.linkPage(linking.itemId, address)
        val name = internalState.titles.firstOrNull { it.itemId == linking.itemId }?.title ?: "it"
        updateInternal { copy(sheet = null, notice = "Looking up $name's review: it updates here when it's read") }
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState(): CommonSenseState {
        val shown = titles.filter { title -> title.matches(query, kind) }
        val lines = shown.map { title -> title.toLine() }
        return CommonSenseState(
            loading = loading,
            sync = SyncLine(label = "Sync now", detail = syncDetailOf(progress, titles), onClick = onSync),
            query = query,
            onQueryChange = onQueryChange,
            filters = TitleKind.entries.map { option -> KindFilter(option.label, option == kind, kindCallbacks.getValue(option)) },
            couldNotFind = lines.filterIndexed { index, _ -> shown[index].state == RatingState.NotFound },
            allTitles = lines,
            letters = letterIndexOf(shown.map { title -> title.sortName }),
            titleSheet = (sheet as? Sheet.Actions)?.let { open -> titles.firstOrNull { it.itemId == open.itemId }?.toSheet() },
            linkSheet = (sheet as? Sheet.Address)?.let { link ->
                LinkSheet(
                    title = titles.firstOrNull { it.itemId == link.itemId }?.title.orEmpty(),
                    address = link.address,
                    notice = link.notice,
                    onAddressChange = onAddressChange,
                    onLookUp = onLookUp,
                    onClose = onSheetClose,
                )
            },
            agePicker = (sheet as? Sheet.Age)?.let { open ->
                val title = titles.firstOrNull { it.itemId == open.itemId }
                OwnAgePicker("${title?.title.orEmpty()}: your age", OWN_AGES, selected = title?.ownAge, onPick = onAgePick, onCancel = onSheetClose)
            },
            notice = notice,
            onBack = onBack,
        )
    }

    /** Whether it's of [kind] and its title has [query] in it (any case, accents ignored). */
    private fun RatedTitle.matches(query: String, kind: TitleKind): Boolean {
        val rightKind = when (kind) {
            TitleKind.All -> true
            TitleKind.Movies -> !isShow
            TitleKind.Shows -> isShow
        }
        return rightKind && (query.isBlank() || title.plain().contains(query.trim().plain()))
    }

    private fun String.plain(): String = Normalizer.normalize(this, Normalizer.Form.NFD).replace(ACCENTS, "").lowercase()

    /** The age in use for the title and where it comes from, then what can be done. */
    private fun RatedTitle.toSheet() = TitleSheet(
        title = title,
        summary = when {
            ownAge != null -> "Set by you to $ownAge+" + (age?.let { " (Common Sense says $it+)" } ?: "")
            age != null -> "Common Sense says $age+"
            officialRatingAge(officialRating) != null -> "Rated $officialRating: ${officialRatingAge(officialRating)}+ (not on Common Sense yet)"
            else -> "No age yet: hidden from age-limited accounts"
        },
        actions = listOfNotNull(
            SheetAction(if (reviewUrl != null) "Change its review" else "Add its review", onLinkReview),
            SheetAction("Set the age yourself", onSetAge),
            SheetAction("Use Common Sense's age", onClearAge).takeIf { ownAge != null },
        ),
        onClose = onSheetClose,
    )

    private fun RatedTitle.toLine() = TitleLine(
        itemId = itemId,
        title = title,
        detail = listOfNotNull(
            year?.toString(),
            if (isShow) "Show" else "Movie",
            when (state) {
                RatingState.Rated -> "Common Sense ${age?.let { "$it+" } ?: "rated"}"
                RatingState.NotFound -> "Not found on Common Sense"
                RatingState.NotLookedUp -> "Not looked up yet"
            },
            ownAge?.let { "Set by you: $it+" },
        ).joinToString(" · "),
        age = ownAge ?: age.takeIf { state == RatingState.Rated },
        isOwnAge = ownAge != null,
        onClick = titleCallbacks.getOrPut(itemId) { { sink(CommonSenseEvent.TitleClicked(itemId)) } },
    )

    private fun syncDetailOf(progress: SyncProgress, titles: List<RatedTitle>): String {
        val rated = titles.count { it.state == RatingState.Rated }
        val summary = "$rated of ${titles.size} rated"
        return when (progress) {
            SyncProgress.Idle -> "$summary. Looks up every title not asked about yet"
            is SyncProgress.Running ->
                if (progress.total == 0) "Getting your library ready…" else "Syncing in the background: ${progress.rated} of ${progress.total} found so far"
            is SyncProgress.Done -> "$summary. Last sync found ${progress.rated} of ${progress.total}"
            is SyncProgress.Failed -> "Stopped: ${progress.reason}. OK to try again"
        }
    }
}
