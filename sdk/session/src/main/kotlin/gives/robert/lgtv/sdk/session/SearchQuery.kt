package gives.robert.lgtv.sdk.session

import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * One press of search (or the end of speaking): the [text], whether it was [spoken] (a
 * description to work out a title from, not a title), and its [number], so searching the same
 * text twice still counts as two.
 */
data class SearchSubmission(val text: String, val spoken: Boolean, val number: Int)

/**
 * What's typed in the search field in Main's bar, for the Search screen under it. Main writes it,
 * the Search presenter collects [text] (debounce it before searching) and [submitted]. Per
 * session: a new user starts with an empty query.
 */
@SingleIn(SessionScope::class)
@Inject
class SearchQuery {
    private val _text = MutableStateFlow("")
    val text: StateFlow<String> = _text.asStateFlow()

    private val _submitted = MutableStateFlow<SearchSubmission?>(null)

    /** The last submission (null before the first): search now, don't wait for the debounce. */
    val submitted: StateFlow<SearchSubmission?> = _submitted.asStateFlow()

    /** The latest text; [submitted] when the user pressed search, [spoken] when it came from the mic. */
    fun update(text: String, submitted: Boolean = false, spoken: Boolean = false) {
        _text.value = text
        if (submitted) _submitted.value = SearchSubmission(text, spoken, (_submitted.value?.number ?: 0) + 1)
    }
}
