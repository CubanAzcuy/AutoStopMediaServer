package gives.robert.lgtv.feature.commonsense.impl

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.commonsense.api.CommonSenseRatings
import gives.robert.lgtv.commonsense.api.CommonSenseSync
import gives.robert.lgtv.commonsense.api.PageLookup
import gives.robert.lgtv.commonsense.api.RatedTitle
import gives.robert.lgtv.commonsense.api.RatingState
import gives.robert.lgtv.commonsense.api.SyncProgress
import gives.robert.lgtv.commonsense.api.commonSenseReviewUrl
import gives.robert.lgtv.commonsense.api.normalizedReviewUrl
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.WhileSetEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.presenter.rememberRetainedScope
import gives.robert.lgtv.sdk.api.library.officialRatingAge
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.ui.shelf.letterIndexOf
import java.text.Normalizer
import kotlinx.coroutines.launch

/**
 * Common Sense for the owner's library: Sync now (in the background, following its progress), the
 * titles a sync couldn't find, and every title. Picking any title offers:
 * - its review's address, read in the background (taken whatever its year): the fix for a title
 *   that wasn't found, or was matched to the wrong review;
 * - an age of your own, when you disagree (it wins over Common Sense and the rating), or going
 *   back to theirs.
 * All of it is the owner's: for a sub account, what would change a rating does nothing.
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(CommonSensePresenter::class)
@Inject
class CommonSensePresenter(
    private val sync: CommonSenseSync,
    private val ratings: CommonSenseRatings,
    private val active: AccountSession,
) : Presenter<CommonSenseEvent, CommonSenseState> {

    /** Which sheet is open for [itemId]. */
    private sealed interface Sheet {
        val itemId: String

        data class Actions(override val itemId: String) : Sheet
        data class Address(override val itemId: String, val address: String, val notice: String? = null) : Sheet
        data class Age(override val itemId: String) : Sheet
    }

    /** A page linked by hand that's being read; [seenReading]: its work has been seen going, so how it ends is this one's. */
    private data class PendingPage(val itemId: String, val seenReading: Boolean = false)

    /** After news of a page being read: what's still [pending], and what to say ([notice]; null: nothing new). */
    private data class PageNews(val pending: PendingPage?, val notice: String? = null)

    companion object {
        /** The ages that can be set by hand. */
        private val OWN_AGES = (2..18).toList()

        /** Accent marks, once split off their letters (so "Amelie" finds "Amélie"). */
        private val ACCENTS = Regex("\\p{Mn}+")
    }

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<CommonSenseState, CommonSenseEvent> {
        var titles by rememberRetained { mutableStateOf<List<RatedTitle>?>(null) }
        // Only titles matching the search text and the kind are listed.
        var query by rememberRetained { mutableStateOf("") }
        var kind by rememberRetained { mutableStateOf(TitleKind.All) }
        var sheet by rememberRetained { mutableStateOf<Sheet?>(null) }
        var notice by rememberRetained { mutableStateOf<String?>(null) }
        var pendingPage by rememberRetained { mutableStateOf<PendingPage?>(null) }
        val progress by sync.progress.collectAsStateWithLifecycle()
        val scope = rememberRetainedScope()

        StartedEffect { ratings.library().collect { rated -> titles = rated } }

        WhileSetEffect(pendingPage?.itemId) { itemId ->
            sync.pageLookup(itemId).collect { lookup ->
                pendingPage?.let { pending ->
                    val news = newsOf(pending, lookup)
                    news.notice?.let { said -> notice = said }
                    pendingPage = news.pending
                }
            }
        }

        val eventSink = rememberEventSink<CommonSenseEvent> { event ->
            if (active !is PrimaryAccountOwner && changesRatings(event)) return@rememberEventSink
            when (event) {
                CommonSenseEvent.SyncClicked -> sync.start()
                is CommonSenseEvent.QueryChanged -> query = event.query
                is CommonSenseEvent.KindPicked -> kind = event.kind
                is CommonSenseEvent.TitleClicked -> sheet = Sheet.Actions(event.itemId)
                // The review it's linked to, or the likeliest page.
                CommonSenseEvent.LinkReviewClicked -> sheet?.let { open -> titles.titleOf(open.itemId) }?.let { title ->
                    sheet = Sheet.Address(title.itemId, title.reviewUrl ?: commonSenseReviewUrl(title.title, show = title.isShow))
                }
                CommonSenseEvent.SetAgeClicked -> sheet?.let { open -> sheet = Sheet.Age(open.itemId) }
                // Sets (or clears) the open title's own age, and closes the sheet.
                CommonSenseEvent.ClearAgeClicked, is CommonSenseEvent.AgePicked -> sheet?.let { open ->
                    val age = (event as? CommonSenseEvent.AgePicked)?.age
                    val name = titles.titleOf(open.itemId)?.title ?: "It"
                    scope.launch {
                        ratings.setOwnAge(open.itemId, age)
                        sheet = null
                        notice = if (age == null) "$name uses Common Sense's age again" else "$name is set to $age+"
                    }
                }
                is CommonSenseEvent.AddressChanged -> (sheet as? Sheet.Address)?.let { open -> sheet = open.copy(address = event.address, notice = null) }
                // A review address is read in the background; anything else says what's wanted.
                CommonSenseEvent.LookUpClicked -> (sheet as? Sheet.Address)?.let { open ->
                    val address = normalizedReviewUrl(open.address)
                    if (address != null) {
                        sync.linkPage(open.itemId, address)
                        pendingPage = PendingPage(open.itemId)
                        sheet = null
                        notice = "Looking up ${titles.titleOf(open.itemId)?.title ?: "it"}'s review: it updates here when it's read"
                    } else {
                        sheet = open.copy(notice = "That isn't a review page: it looks like commonsensemedia.org/movie-reviews/…")
                    }
                }
                CommonSenseEvent.SheetClosed -> sheet = null
                CommonSenseEvent.BackPressed -> navigator.back()
            }
        }

        val shown = remember(titles, query, kind) { titles.orEmpty().filter { title -> title.matches(query, kind) } }
        val open = sheet
        val openTitle = open?.let { titles.titleOf(it.itemId) }
        return Screen(
            CommonSenseState(
                loading = titles == null,
                syncDetail = remember(progress, titles) { syncDetailOf(progress, titles.orEmpty()) },
                query = query,
                kind = kind,
                couldNotFind = remember(shown) { shown.filter { it.state == RatingState.NotFound }.map { it.toLine() } },
                allTitles = remember(shown) { shown.map { it.toLine() } },
                letters = remember(shown) { letterIndexOf(shown.map { title -> title.sortName }) },
                titleSheet = if (open is Sheet.Actions) openTitle?.toSheet() else null,
                linkSheet = (open as? Sheet.Address)?.let { link -> LinkSheet(openTitle?.title.orEmpty(), link.address, link.notice) },
                agePicker = if (open is Sheet.Age) OwnAgePicker("${openTitle?.title.orEmpty()}: your age", OWN_AGES, selected = openTitle?.ownAge) else null,
                notice = notice,
            ),
            eventSink,
        )
    }

    /** Whether [event] starts a lookup or sets an age. */
    private fun changesRatings(event: CommonSenseEvent): Boolean = when (event) {
        CommonSenseEvent.SyncClicked, CommonSenseEvent.LookUpClicked, CommonSenseEvent.ClearAgeClicked, is CommonSenseEvent.AgePicked -> true
        else -> false
    }

    /** A failure or success from before this lookup was seen reading is an older one's: ignored. */
    private fun newsOf(pending: PendingPage, lookup: PageLookup): PageNews = when {
        lookup == PageLookup.Reading -> PageNews(pending.copy(seenReading = true))
        !pending.seenReading -> PageNews(pending)
        lookup is PageLookup.Failed -> PageNews(pending = null, notice = "Couldn't read that page: ${lookup.reason}")
        else -> PageNews(pending = null)
    }

    private fun List<RatedTitle>?.titleOf(itemId: String): RatedTitle? = this?.firstOrNull { title -> title.itemId == itemId }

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
            SheetAction(if (reviewUrl != null) "Change its review" else "Add its review", CommonSenseEvent.LinkReviewClicked),
            SheetAction("Set the age yourself", CommonSenseEvent.SetAgeClicked),
            SheetAction("Use Common Sense's age", CommonSenseEvent.ClearAgeClicked).takeIf { ownAge != null },
        ),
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
