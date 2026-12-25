package gives.robert.lgtv.commonsense.impl

import android.content.SharedPreferences
import gives.robert.lgtv.commonsense.api.CommonSenseLookup

/**
 * The runs started but not yet being checked, saved so that a worker run again reuses its run
 * instead of starting (and paying for) another. By work name; a run is only reused for the same
 * titles or pages.
 */
internal class StartedRuns(private val preferences: SharedPreferences) {

    /** The run saved for [work] asking about [asked], else the one [start] makes, saved at once. */
    suspend fun startOnce(work: String, asked: List<String>, start: suspend () -> CommonSenseLookup): CommonSenseLookup {
        savedRun(preferences.getString(work, null), asked)?.let { saved -> return saved }
        val started = start()
        preferences.edit().putString(work, runRecord(started, asked)).commit()
        return started
    }

    fun forget(work: String) {
        preferences.edit().remove(work).apply()
    }
}

/** A run as saved: what it was asked, its id and its results' id, one a line. */
internal fun runRecord(run: CommonSenseLookup, asked: List<String>): String =
    listOf(fingerprintOf(asked), run.id, run.resultsId).joinToString("\n")

/** The run in [record], if it was asked about [asked] (in any order). */
internal fun savedRun(record: String?, asked: List<String>): CommonSenseLookup? {
    val (fingerprint, runId, resultsId) = record?.split("\n")?.takeIf { lines -> lines.size == 3 } ?: return null
    return CommonSenseLookup(id = runId, resultsId = resultsId).takeIf { fingerprint == fingerprintOf(asked) }
}

private fun fingerprintOf(asked: List<String>): String = asked.sorted().joinToString("\n").hashCode().toString()
