package gives.robert.lgtv.data.library.impl.clock

import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlayMethod
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.sdk.api.library.PlaybackStream
import gives.robert.lgtv.sdk.api.library.StreamFormat
import gives.robert.lgtv.sdk.api.ApiResult
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.storage.api.LibraryOwner
import gives.robert.lgtv.testing.FakeCatalogStore
import gives.robert.lgtv.testing.FakeLibraryApi
import gives.robert.lgtv.testing.FakeSignInManager
import gives.robert.lgtv.testing.TestSession
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import kotlin.time.Duration.Companion.minutes
import kotlin.time.TestTimeSource
import kotlin.time.Duration.Companion.seconds

class WatchClockTest {
    private val timed = SubAccountSession(TestSession as PrimaryAccountOwner, SubProfile("sub-1", "Sam", maxAge = 8, look = SubAccountLook.GRID, timed = true, allowance = 30.minutes))
    private val stream = PlaybackStream(PlayMethod.DIRECT_PLAY, StreamFormat.FILE, "http://den/e1")
    private fun report(event: PlaybackEvent) =
        PlaybackReport("e1", event, 0.minutes, duration = 22.minutes, paused = false, stream = stream, versionId = null, audioId = null, subtitleId = null)

    @Test
    fun onlyTimeSpentWatchingCounts() = runTest {
        val time = TestTimeSource()
        val signIn = FakeSignInManager()
        val clock = DefaultWatchClock(timed, signIn, timeSource = time)
        clock.played(report(PlaybackEvent.STARTED))
        // 20 minutes of reports, 30 seconds apart.
        repeat(40) {
            time += 30.seconds
            clock.played(report(PlaybackEvent.PROGRESS))
        }
        assertEquals(WatchSession.Active(minutesLeft = 10), clock.session.value)
        // A gap longer than a minute (paused in the background) isn't counted.
        time += 5.minutes
        clock.played(report(PlaybackEvent.PROGRESS))
        assertEquals(WatchSession.Active(minutesLeft = 10), clock.session.value)
    }

}
