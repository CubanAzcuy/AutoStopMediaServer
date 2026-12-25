package gives.robert.lgtv.testing

import gives.robert.lgtv.data.library.api.EndingReports
import gives.robert.lgtv.sdk.api.library.MediaItem

/** [EndingReports] that saves at once: [reported] holds each title's id and where its ending was seen. */
class FakeEndingReports : EndingReports {
    val reported = mutableListOf<Pair<String, Long>>()

    override fun report(item: MediaItem, positionMs: Long, onSaved: () -> Unit) {
        reported += item.id to positionMs
        onSaved()
    }
}
