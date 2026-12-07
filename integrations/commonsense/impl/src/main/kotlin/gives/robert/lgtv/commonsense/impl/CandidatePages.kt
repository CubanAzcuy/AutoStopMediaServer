package gives.robert.lgtv.commonsense.impl

import gives.robert.lgtv.ai.api.LanguageModel
import gives.robert.lgtv.commonsense.api.commonSenseReviewUrl
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogKind
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.withTimeout
import kotlin.coroutines.cancellation.CancellationException
import kotlin.time.Duration.Companion.seconds

/**
 * Review pages that might be a title's, for when Common Sense's search missed it: the language
 * model's suggestions (it knows US titles: Arrietty is "the-secret-world-of-arrietty", Star Wars
 * is "star-wars-episode-iv-a-new-hope"), then guesses from the title (the plain slug, and the
 * "-0" / "-1" Common Sense gives a second film of the same name). They're only candidates: each
 * is read and kept only if its year and kind fit (see fits).
 */
internal class CandidatePages(private val model: LanguageModel) {

    companion object {
        private val REVIEW_URL = Regex("""https://www\.commonsensemedia\.org/(?:movie|tv)-reviews/[a-z0-9-]+""")

        /** How long the model gets per title (the on-device fallback is far slower: it's skipped). */
        private val ANSWER_TIME = 20.seconds
        private const val SUGGESTIONS = 3
        private const val ANSWER_TOKENS = 160
    }

    /** [item]'s candidate pages, best first, no repeats. */
    suspend fun forItem(item: CatalogItem): List<String> = (suggested(item) + guessed(item)).distinct()

    private suspend fun suggested(item: CatalogItem): List<String> {
        val kind = if (item.kind == CatalogKind.SHOW) "TV show" else "movie"
        val year = item.year?.let { " ($it)" }.orEmpty()
        val instruction = "Give the Common Sense Media review page URLs for the $kind \"${item.title}\"$year. " +
            "It may be listed under its US title. Reply with only up to $SUGGESTIONS URLs on commonsensemedia.org, best first, one per line."
        val answer = try {
            withTimeout(ANSWER_TIME) { model.answer(instruction, maxTokens = ANSWER_TOKENS) }
        } catch (_: TimeoutCancellationException) {
            null
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            null
        }
        return REVIEW_URL.findAll(answer.orEmpty()).map { match -> match.value }.distinct().take(SUGGESTIONS).toList()
    }

    private fun guessed(item: CatalogItem): List<String> {
        val base = commonSenseReviewUrl(item.title, show = item.kind == CatalogKind.SHOW)
        return listOf(base, "$base-0", "$base-1")
    }
}
