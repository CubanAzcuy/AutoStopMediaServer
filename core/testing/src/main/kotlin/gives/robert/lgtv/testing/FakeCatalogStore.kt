package gives.robert.lgtv.testing

import gives.robert.lgtv.storage.api.AgeFacts
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogKind
import gives.robert.lgtv.storage.api.CatalogRating
import gives.robert.lgtv.storage.api.CatalogStore
import gives.robert.lgtv.storage.api.LibraryOwner
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map

/** The one [CatalogStore] for tests: in memory. [libraries] and [reviews] are what was saved. */
class FakeCatalogStore : CatalogStore {
    val libraries = mutableMapOf<Pair<LibraryOwner, CatalogKind>, List<CatalogItem>>()
    private val links = MutableStateFlow<Map<Pair<String, String>, CommonSenseReview?>>(emptyMap())
    val reviews: Map<Pair<String, String>, CommonSenseReview?> get() = links.value

    override suspend fun saveLibrary(owner: LibraryOwner, kind: CatalogKind, items: List<CatalogItem>) {
        libraries[owner to kind] = items
    }

    override suspend fun notLookedUp(owner: LibraryOwner): List<CatalogItem> =
        libraries.filterKeys { (savedOwner, _) -> savedOwner == owner }.values.flatten()
            .filter { item -> (owner.baseUrl to item.itemId) !in links.value }
            .sortedBy { item -> item.sortName }

    override suspend fun saveCommonSense(baseUrl: String, found: Map<String, CommonSenseReview>, notFound: List<String>) {
        links.value = links.value + found.mapKeys { (itemId, _) -> baseUrl to itemId } + notFound.associate { itemId -> (baseUrl to itemId) to null }
    }

    val savedCandidates = mutableMapOf<String, Map<String, List<String>>>()

    override suspend fun saveCandidates(baseUrl: String, candidates: Map<String, List<String>>) {
        savedCandidates[baseUrl] = candidates
    }

    override suspend fun candidates(baseUrl: String): Map<String, List<String>> = savedCandidates[baseUrl].orEmpty()

    override suspend fun clearCandidates(baseUrl: String) {
        savedCandidates.remove(baseUrl)
    }

    override suspend fun items(owner: LibraryOwner, itemIds: Collection<String>): List<CatalogItem> =
        libraries.filterKeys { (savedOwner, _) -> savedOwner == owner }.values.flatten().filter { item -> item.itemId in itemIds }

    override suspend fun runtimes(owner: LibraryOwner): Map<String, Long> =
        libraries.filterKeys { (savedOwner, _) -> savedOwner == owner }.values.flatten()
            .mapNotNull { item -> item.runtimeMs?.let { item.itemId to it } }.toMap()

    /** Set what [ageFacts] answers, per item id. */
    val savedAgeFacts = mutableMapOf<String, AgeFacts>()

    override suspend fun ageFacts(owner: LibraryOwner): Map<String, AgeFacts> = savedAgeFacts

    /** Ages set by hand: (server, item id) → age. */
    val ownAges = MutableStateFlow<Map<Pair<String, String>, Int>>(emptyMap())

    override suspend fun setOwnAge(baseUrl: String, itemId: String, age: Int?) {
        ownAges.value = if (age == null) ownAges.value - (baseUrl to itemId) else ownAges.value + ((baseUrl to itemId) to age)
    }

    override fun observeOwnAge(baseUrl: String, itemId: String): Flow<Int?> = ownAges.map { saved -> saved[baseUrl to itemId] }

    override fun observeRatings(owner: LibraryOwner): Flow<List<CatalogRating>> = combine(links, ownAges) { saved, own ->
        libraries.filterKeys { (savedOwner, _) -> savedOwner == owner }.values.flatten().sortedBy { item -> item.sortName }.map { item ->
            val key = owner.baseUrl to item.itemId
            val review = saved[key]
            CatalogRating(item, lookedUp = key in saved, reviewUrl = review?.url, commonSenseAge = review?.ageRecommendation, ownAge = own[key])
        }
    }

    override fun observeCommonSense(baseUrl: String, itemId: String): Flow<CommonSenseReview?> =
        links.map { saved -> saved[baseUrl to itemId] }
}
