package gives.robert.lgtv.testing

import gives.robert.lgtv.commonsense.api.CommonSenseRatings
import gives.robert.lgtv.commonsense.api.CommonSenseReview
import gives.robert.lgtv.commonsense.api.CommonSenseSync
import gives.robert.lgtv.commonsense.api.RatedTitle
import gives.robert.lgtv.commonsense.api.SyncProgress
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map

/** The one [CommonSenseSync] for tests: [starts] counts start(); set [progress] to move it along. */
class FakeCommonSenseSync : CommonSenseSync {
    override val progress = MutableStateFlow<SyncProgress>(SyncProgress.Idle)
    var starts = 0
        private set

    /** Pages linked by hand: item id → page URL. */
    val linked = mutableMapOf<String, String>()

    override fun start() {
        starts++
    }

    override fun linkPage(itemId: String, pageUrl: String) {
        linked[itemId] = pageUrl
    }
}

/**
 * The one [CommonSenseRatings] for tests: [reviews] by item id (change it to rate one mid-test),
 * and [titles] for the library list.
 */
class FakeCommonSenseRatings(initial: Map<String, CommonSenseReview> = emptyMap()) : CommonSenseRatings {
    val reviews = MutableStateFlow(initial)
    val titles = MutableStateFlow<List<RatedTitle>>(emptyList())
    override fun review(itemId: String): Flow<CommonSenseReview?> = reviews.map { saved -> saved[itemId] }
    override fun library(): Flow<List<RatedTitle>> = titles

    /** Ages set by hand, by item id. */
    val ownAges = mutableMapOf<String, Int?>()
    private val ownAgeFlow = MutableStateFlow<Map<String, Int?>>(emptyMap())

    override fun ownAge(itemId: String): Flow<Int?> = ownAgeFlow.map { saved -> saved[itemId] }

    override suspend fun setOwnAge(itemId: String, age: Int?) {
        ownAges[itemId] = age
        ownAgeFlow.value = ownAges.toMap()
        titles.value = titles.value.map { title -> if (title.itemId == itemId) title.copy(ownAge = age) else title }
    }
}
