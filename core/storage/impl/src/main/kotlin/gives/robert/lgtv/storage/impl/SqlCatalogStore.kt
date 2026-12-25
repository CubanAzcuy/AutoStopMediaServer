package gives.robert.lgtv.storage.impl

import gives.robert.lgtv.storage.api.AgeFacts
import app.cash.sqldelight.coroutines.asFlow
import app.cash.sqldelight.coroutines.mapToList
import app.cash.sqldelight.coroutines.mapToOneOrNull
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.commonsense.api.ContentArea
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogRating
import gives.robert.lgtv.storage.api.CatalogKind
import gives.robert.lgtv.storage.api.CatalogStore
import gives.robert.lgtv.storage.api.LibraryOwner
import gives.robert.lgtv.storage.db.Common_sense_review
import gives.robert.lgtv.storage.db.Library_item
import gives.robert.lgtv.storage.db.LookingGlassDatabase
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext
import kotlin.time.Clock

/** [CatalogStore] on the app's SQLite database (LibraryItem.sq, CommonSense.sq). */
@ContributesBinding(AppScope::class)
@Inject
class SqlCatalogStore(
    private val database: LookingGlassDatabase,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val clock: Clock = Clock.System,
) : CatalogStore {

    companion object {
        /** Between genres in the genres column (a genre never contains it). */
        private const val GENRE_SEPARATOR = "|"
    }

    private val library get() = database.libraryItemQueries
    private val commonSense get() = database.commonSenseQueries

    override suspend fun saveLibrary(owner: LibraryOwner, kind: CatalogKind, items: List<CatalogItem>) = withContext(io) {
        val now = clock.now().toEpochMilliseconds()
        database.transaction {
            items.forEach { item -> library.upsert(item.toRow(owner, now)) }
            library.deleteNotSeenSince(owner.baseUrl, owner.userId, kind.code(), now)
        }
    }

    override suspend fun notLookedUp(owner: LibraryOwner): List<CatalogItem> = withContext(io) {
        library.selectNotLookedUp(owner.baseUrl, owner.userId).executeAsList().map { row -> row.toItem() }
    }

    override suspend fun saveCommonSense(baseUrl: String, found: Map<String, CommonSenseReview>, notFound: List<String>) =
        withContext(io) {
            val now = clock.now().toEpochMilliseconds()
            database.transaction {
                found.forEach { (itemId, review) ->
                    saveReview(review.toRow(now))
                    commonSense.link(baseUrl, itemId, review.url, now)
                }
                notFound.forEach { itemId -> commonSense.link(baseUrl, itemId, null, now) }
            }
        }

    override suspend fun saveCandidates(baseUrl: String, candidates: Map<String, List<String>>) = withContext(io) {
        database.transaction {
            commonSense.clearCandidates(baseUrl)
            candidates.forEach { (itemId, pages) -> pages.forEach { page -> commonSense.addCandidate(baseUrl, itemId, page) } }
        }
    }

    override suspend fun candidates(baseUrl: String): Map<String, List<String>> = withContext(io) {
        commonSense.selectCandidates(baseUrl).executeAsList().groupBy({ row -> row.item_id }, { row -> row.page_url })
    }

    override suspend fun clearCandidates(baseUrl: String) = withContext(io) {
        commonSense.clearCandidates(baseUrl)
        Unit
    }

    override suspend fun items(owner: LibraryOwner, itemIds: Collection<String>): List<CatalogItem> = withContext(io) {
        itemIds.mapNotNull { itemId -> library.selectOne(owner.baseUrl, owner.userId, itemId).executeAsOneOrNull()?.toItem() }
    }

    override suspend fun runtimes(owner: LibraryOwner): Map<String, Long> = withContext(io) {
        library.selectRuntimes(owner.baseUrl, owner.userId).executeAsList().associate { row -> row.item_id to checkNotNull(row.runtime_ms) }
    }

    override suspend fun ageFacts(owner: LibraryOwner): Map<String, AgeFacts> = withContext(io) {
        library.selectAgeFacts(owner.baseUrl, owner.userId).executeAsList().associate { row ->
            row.item_id to AgeFacts(officialRating = row.official_rating, commonSenseAge = row.age_recommendation?.toInt(), ownAge = row.own_age?.toInt())
        }
    }

    override fun observeRatings(owner: LibraryOwner): Flow<List<CatalogRating>> =
        library.selectRatings(owner.baseUrl, owner.userId).asFlow().mapToList(io).map { rows ->
            rows.map { row ->
                CatalogRating(
                    item = Library_item(
                        row.base_url, row.user_id, row.item_id, row.kind, row.title, row.sort_name, row.year,
                        row.overview, row.genres, row.official_rating, row.poster_url, row.updated_at, row.runtime_ms,
                    ).toItem(),
                    lookedUp = row.looked_up,
                    reviewUrl = row.review_url,
                    commonSenseAge = row.age_recommendation?.toInt(),
                    ownAge = row.own_age?.toInt(),
                )
            }
        }

    override suspend fun setOwnAge(baseUrl: String, itemId: String, age: Int?) = withContext(io) {
        if (age == null) library.clearOwnAge(baseUrl, itemId) else library.setOwnAge(baseUrl, itemId, age.toLong(), clock.now().toEpochMilliseconds())
        Unit
    }

    override fun observeOwnAge(baseUrl: String, itemId: String): Flow<Int?> =
        library.selectOwnAge(baseUrl, itemId).asFlow().mapToOneOrNull(io).map { age -> age?.toInt() }

    override fun observeCommonSense(baseUrl: String, itemId: String): Flow<CommonSenseReview?> =
        commonSense.selectForItem(baseUrl, itemId).asFlow().mapToOneOrNull(io).map { row -> row?.toReview() }

    private fun saveReview(review: Common_sense_review) = commonSense.upsertReview(
        url = review.url,
        title = review.title,
        year = review.year,
        media_type = review.media_type,
        age_recommendation = review.age_recommendation,
        official_rating = review.official_rating,
        overall_rating = review.overall_rating,
        parents_say = review.parents_say,
        kids_say = review.kids_say,
        verdict = review.verdict,
        positive_messages = review.positive_messages,
        positive_role_models = review.positive_role_models,
        diverse_representations = review.diverse_representations,
        violence = review.violence,
        sex = review.sex,
        language = review.language,
        consumerism = review.consumerism,
        drinking_drugs_smoking = review.drinking_drugs_smoking,
        fetched_at = review.fetched_at,
    )

    private fun CatalogKind.code(): String = when (this) {
        CatalogKind.MOVIE -> "movie"
        CatalogKind.SHOW -> "show"
    }

    private fun CatalogItem.toRow(owner: LibraryOwner, now: Long) = Library_item(
        base_url = owner.baseUrl,
        user_id = owner.userId,
        item_id = itemId,
        kind = kind.code(),
        title = title,
        sort_name = sortName,
        year = year?.toLong(),
        overview = overview,
        genres = genres.joinToString(GENRE_SEPARATOR),
        official_rating = officialRating,
        poster_url = posterUrl,
        updated_at = now,
        runtime_ms = runtimeMs,
    )

    private fun Library_item.toItem() = CatalogItem(
        itemId = item_id,
        kind = if (kind == "show") CatalogKind.SHOW else CatalogKind.MOVIE,
        title = title,
        sortName = sort_name,
        year = year?.toInt(),
        overview = overview,
        genres = genres.split(GENRE_SEPARATOR).filter { genre -> genre.isNotEmpty() },
        officialRating = official_rating,
        posterUrl = poster_url,
        runtimeMs = runtime_ms,
    )

    private fun CommonSenseReview.toRow(now: Long) = Common_sense_review(
        url = url,
        title = title,
        year = year?.toLong(),
        media_type = mediaType,
        age_recommendation = ageRecommendation?.toLong(),
        official_rating = officialRating,
        overall_rating = overallRating?.toLong(),
        parents_say = parentsSay?.toLong(),
        kids_say = kidsSay?.toLong(),
        verdict = verdict,
        positive_messages = contentAreas[ContentArea.PositiveMessages]?.toLong(),
        positive_role_models = contentAreas[ContentArea.PositiveRoleModels]?.toLong(),
        diverse_representations = contentAreas[ContentArea.DiverseRepresentations]?.toLong(),
        violence = contentAreas[ContentArea.Violence]?.toLong(),
        sex = contentAreas[ContentArea.Sex]?.toLong(),
        language = contentAreas[ContentArea.Language]?.toLong(),
        consumerism = contentAreas[ContentArea.Consumerism]?.toLong(),
        drinking_drugs_smoking = contentAreas[ContentArea.DrinkingDrugsSmoking]?.toLong(),
        fetched_at = now,
    )

    private fun Common_sense_review.toReview() = CommonSenseReview(
        url = url,
        title = title,
        year = year?.toInt(),
        mediaType = media_type,
        ageRecommendation = age_recommendation?.toInt(),
        officialRating = official_rating,
        overallRating = overall_rating?.toInt(),
        parentsSay = parents_say?.toInt(),
        kidsSay = kids_say?.toInt(),
        verdict = verdict,
        contentAreas = listOfNotNull(
            positive_messages?.let { ContentArea.PositiveMessages to it.toInt() },
            positive_role_models?.let { ContentArea.PositiveRoleModels to it.toInt() },
            diverse_representations?.let { ContentArea.DiverseRepresentations to it.toInt() },
            violence?.let { ContentArea.Violence to it.toInt() },
            sex?.let { ContentArea.Sex to it.toInt() },
            language?.let { ContentArea.Language to it.toInt() },
            consumerism?.let { ContentArea.Consumerism to it.toInt() },
            drinking_drugs_smoking?.let { ContentArea.DrinkingDrugsSmoking to it.toInt() },
        ).toMap(),
    )
}
