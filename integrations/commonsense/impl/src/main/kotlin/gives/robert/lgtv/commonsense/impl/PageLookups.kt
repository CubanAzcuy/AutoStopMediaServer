package gives.robert.lgtv.commonsense.impl

import androidx.work.WorkInfo
import gives.robert.lgtv.commonsense.api.PageLookup

/**
 * A page lookup from its workers' states (each with its failure reason, if it gave one): reading
 * while any is still to finish, else how they ended.
 */
internal fun pageLookupOf(work: List<Pair<WorkInfo.State, String?>>): PageLookup {
    if (work.any { (state, _) -> !state.isFinished }) return PageLookup.Reading
    val failed = work.firstOrNull { (state, _) -> state == WorkInfo.State.FAILED }
    return when {
        failed != null -> PageLookup.Failed(failed.second ?: "the lookup failed")
        work.any { (state, _) -> state == WorkInfo.State.SUCCEEDED } -> PageLookup.Read
        else -> PageLookup.None
    }
}
