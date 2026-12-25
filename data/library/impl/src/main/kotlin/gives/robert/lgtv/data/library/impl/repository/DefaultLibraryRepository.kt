package gives.robert.lgtv.data.library.impl.repository

import android.util.Log
import gives.robert.lgtv.coroutines.launchToFinish
import gives.robert.lgtv.data.library.api.ItemChoice
import gives.robert.lgtv.data.library.api.LibraryRepository
import gives.robert.lgtv.data.library.impl.clock.DefaultWatchClock
import gives.robert.lgtv.data.library.impl.rules.AgeRule
import gives.robert.lgtv.data.library.impl.rules.TimeRule
import gives.robert.lgtv.data.library.impl.watching.TraktStep
import gives.robert.lgtv.data.library.impl.watching.Watching
import gives.robert.lgtv.sdk.api.ApiError
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.api.library.Extra
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.ShelfKey
import gives.robert.lgtv.sdk.api.library.Shelves
import gives.robert.lgtv.storage.api.AccountItemStore
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.StoredChoice
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit

/**
 * [LibraryRepository]: asks the [server] once, then runs what comes back through the same steps
 * for every account:
 * 1. [age]: drop what's over the age limit;
 * 2. [watching]: this account's resume points and watched marks;
 * 3. [trakt]: watched on Trakt shows as watched (a linked account; playing and marking go there too);
 * 4. [time]: drop what doesn't fit in the time left (after 2: what's left of a title counts).
 * A sub account's titles also lose their links out of the app (no [outsideLinks]).
 * Favourites, picks and rewatches are this account's, on this TV ([items], as [account]). The
 * owner's full lists are saved for Common Sense ([catalogSaver]; null for a sub account).
 */
internal class DefaultLibraryRepository(
    private val server: LibraryApi,
    private val age: AgeRule,
    private val time: TimeRule,
    private val watching: Watching,
    private val trakt: TraktStep,
    private val clock: DefaultWatchClock,
    /** Whether titles keep their links to other apps (YouTube trailers): the owner's only. */
    private val outsideLinks: Boolean,
    private val items: AccountItemStore,
    private val account: AccountKey,
    private val catalogSaver: CatalogSaver?,
    /** The session's scope: saves and reports outlive the screen that asked, and always finish. */
    private val sessionScope: CoroutineScope,
    private val io: CoroutineDispatcher,
) : LibraryRepository {

    companion object {
        private const val TAG = "LibraryRepository"

        /** Random picks ask for this many times as many while a rule drops titles. */
        private const val OVERSAMPLE = 3

        /** Most favourites read back for a list (each is its own request). */
        private const val MAX_FAVORITES = 60

        /** Lookups of titles allowed by hand running at once. */
        private const val LOOKUPS_AT_ONCE = 4
    }

    /** Playback reports go one at a time, in order. */
    private val reporting = Mutex()

    /** Marks and picks, saved in order (see [saving]). */
    private val saves = Mutex()

    private val played = mutableSetOf<String>()
    override val playedThisSignIn: Set<String> get() = synchronized(played) { played.toSet() }

    // ── Lists ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun fetchHome(): ApiResult<Shelves> = when (val home = server.fetchHome()) {
        is ApiResult.Error -> home
        is ApiResult.Content -> {
            val own = watching.continueWatching()
            val shelves = linkedMapOf<ShelfKey, List<MediaItem>>()
            if (own != null) shelves[ShelfKey.CONTINUE_WATCHING] = loadAll(own)
            home.value.forEach { (key, titles) ->
                if (own == null || key != ShelfKey.CONTINUE_WATCHING) shelves[key] = shown(titles)
            }
            ApiResult.Content(shelves.filterValues { titles -> titles.isNotEmpty() })
        }
    }

    override suspend fun fetchAll(type: LibraryType): ApiResult<List<MediaItem>> = when (val all = server.fetchAll(type)) {
        is ApiResult.Error -> all
        is ApiResult.Content -> {
            catalogSaver?.save(type, all.value)
            val byHand = allowedByHand(all.value) { saved -> saved.kind == type.catalogKind() }
            ApiResult.Content(shown(all.value.withInTitleOrder(byHand)))
        }
    }

    override suspend fun favorites(): ApiResult<List<MediaItem>> =
        ApiResult.Content(loadAll(items.favorites(account).take(MAX_FAVORITES)).map { title -> title.favorite(true) })

    override suspend fun randomItems(type: LibraryType, count: Int) = server.randomItems(type, count * oversample()).shown(count)
    override suspend fun randomEpisodes(count: Int) = server.randomEpisodes(count * oversample()).shown(count)
    override suspend fun similar(itemId: String, limit: Int) = server.similar(itemId, limit).shown()
    override suspend fun episodes(seriesId: String) = server.episodes(seriesId).shown()

    override suspend fun search(query: String): ApiResult<List<MediaItem>> = when (val found = server.search(query)) {
        is ApiResult.Error -> found
        is ApiResult.Content -> {
            val words = query.trim()
            val byHand = allowedByHand(found.value) { saved -> words.isNotEmpty() && saved.title.contains(words, ignoreCase = true) }
            ApiResult.Content(shown(found.value + byHand))
        }
    }

    override suspend fun rewatched(limit: Int): List<MediaItem> = loadAll(items.rewatched(account, limit))

    // ── One title ──────────────────────────────────────────────────────────────────────────────

    /** Opening a title counts as picking something (the idle clock starts again). Not time-limited: what's open can be seen. */
    override suspend fun details(itemId: String): ApiResult<MediaItem> {
        clock.picked()
        return when (val found = server.details(itemId)) {
            is ApiResult.Error -> found
            is ApiResult.Content -> {
                val allowed = seen(listOf(found.value)).firstOrNull()
                if (allowed == null) ApiResult.Error(ApiError.NotSupported("this title at this account's age limit"))
                else ApiResult.Content(allowed.favorite(itemId in items.favorites(account)))
            }
        }
    }

    override suspend fun nextEpisode(episodeId: String): ApiResult<MediaItem?> = when (val next = server.nextEpisode(episodeId)) {
        is ApiResult.Error -> next
        is ApiResult.Content -> ApiResult.Content(shown(listOfNotNull(next.value)).firstOrNull())
    }

    /** Age and watching, but no time rule: the player checks the time when the user asks for it. */
    override suspend fun previousEpisode(episodeId: String): ApiResult<MediaItem?> = when (val previous = server.previousEpisode(episodeId)) {
        is ApiResult.Error -> previous
        is ApiResult.Content -> ApiResult.Content(seen(listOfNotNull(previous.value)).firstOrNull())
    }

    /** Bonus videos aren't rated, so an age-limited account gets none. */
    override suspend fun extras(itemId: String): ApiResult<List<Extra>> =
        if (age.limits) ApiResult.Content(emptyList()) else server.extras(itemId)

    override suspend fun possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?): ApiResult<List<PlaybackStream>> =
        server.possibleStreams(itemId, versionId, audioId, subtitleId)

    // ── Changes ────────────────────────────────────────────────────────────────────────────────

    override suspend fun setPlayed(itemId: String, played: Boolean): ApiResult<Unit> = saving {
        val result = watching.setPlayed(itemId, played)
        if (result is ApiResult.Content) trakt.setPlayed(itemId, played)
        result
    }

    override suspend fun setFavorite(itemId: String, favorite: Boolean): ApiResult<Unit> = saving {
        items.setFavorite(account, itemId, favorite)
        ApiResult.Content(Unit)
    }

    override fun reportPlayback(report: PlaybackReport) {
        if (report.event == PlaybackEvent.STARTED) synchronized(played) { played += report.itemId }
        clock.played(report)
        sessionScope.launchToFinish(io) {
            reporting.withLock {
                val result = watching.report(report)
                if (result is ApiResult.Error) Log.w(TAG, "report ${report.event} failed: ${result.type}")
                trakt.report(report)
            }
        }
    }

    override suspend fun choice(itemId: String): ItemChoice? = items.choice(account, itemId)?.let { stored ->
        ItemChoice(stored.versionId, stored.audioId, stored.audioLanguage, stored.subtitleId, stored.subtitleLanguage)
    }

    override suspend fun saveChoice(itemId: String, choice: ItemChoice) = saving {
        items.saveChoice(account, itemId, StoredChoice(choice.versionId, choice.audioId, choice.audioLanguage, choice.subtitleId, choice.subtitleLanguage))
    }

    /**
     * Runs a save in the session's scope, one at a time in the order asked, and waits for it: a
     * screen closed half way stops waiting, not the save.
     */
    private suspend fun <T> saving(save: suspend () -> T): T =
        sessionScope.async(start = CoroutineStart.UNDISPATCHED) { saves.withLock { save() } }.await()

    // ── The steps ──────────────────────────────────────────────────────────────────────────────

    /** [titles] as this account sees them: allowed for its age, with its own watching (and Trakt's), fitting its time. */
    private suspend fun shown(titles: List<MediaItem>): List<MediaItem> = time.keep(seen(titles))

    /** Every step but the time one: what may be opened, whether or not it fits now. */
    private suspend fun seen(titles: List<MediaItem>): List<MediaItem> {
        val seen = trakt.adjust(watching.adjust(age.keep(titles)))
        return if (outsideLinks) seen else seen.map { title -> title.copy(remoteTrailers = emptyList()) }
    }

    private suspend fun ApiResult<List<MediaItem>>.shown(count: Int = Int.MAX_VALUE): ApiResult<List<MediaItem>> = when (this) {
        is ApiResult.Error -> this
        is ApiResult.Content -> ApiResult.Content(shown(value).take(count))
    }

    /** Titles by id (saved on this TV), through the same steps; any the server no longer has are left out. Not a pick. */
    private suspend fun loadAll(ids: List<String>): List<MediaItem> = coroutineScope {
        val found = ids.map { id -> async { server.details(id) } }.awaitAll()
        shown(found.mapNotNull { result -> (result as? ApiResult.Content)?.value })
    }

    /**
     * The titles allowed by hand above the server's ceiling that [matches] and aren't in [listed]
     * (the server leaves them out of its lists), each asked for by id, which the ceiling doesn't limit.
     * Nothing is asked when there are none.
     */
    private suspend fun allowedByHand(listed: List<MediaItem>, matches: (CatalogItem) -> Boolean): List<MediaItem> {
        val allowed = age.allowedAboveCeiling().filter(matches)
        if (allowed.isEmpty()) return emptyList()
        val listedIds = listed.mapTo(HashSet()) { title -> title.id }
        val lookups = Semaphore(LOOKUPS_AT_ONCE)
        return coroutineScope {
            allowed.filter { saved -> saved.itemId !in listedIds }
                .map { saved -> async { lookups.withPermit { server.details(saved.itemId) } } }
                .awaitAll()
                .mapNotNull { result -> (result as? ApiResult.Content)?.value }
        }
    }

    private fun oversample(): Int = if (age.limits || time.limits) OVERSAMPLE else 1

    private fun MediaItem.favorite(isFavorite: Boolean) = copy(userData = userData.copy(isFavorite = isFavorite))
}
