package gives.robert.lgtv.feature.search.impl.gridsearch

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import gives.robert.lgtv.data.library.api.EndReason
import gives.robert.lgtv.data.library.api.WatchSession
import gives.robert.lgtv.feature.accounts.api.Accounts
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.testing.FakeLibraryRepository
import gives.robert.lgtv.testing.FakeWatchClock
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import kotlin.time.Duration.Companion.minutes

class GridSearchPresenterTest {

    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun timeUpBlocksThePageAndOkGoesToAccounts() = runTest {
        val clock = FakeWatchClock(left = 5.minutes)
        val navigator = RecordingNavigator()
        val presenter = GridSearchPresenter(FakeLibraryRepository(), clock)
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(Channel<GridSearchEvent>().receiveAsFlow(), navigator) }.test {
            var state = awaitItem()
            assertEquals(null, state.timeUp)
            clock.session.value = WatchSession.Ended(EndReason.NO_TIME_LEFT)
            while (state.timeUp == null) state = awaitItem()
            assertEquals("There's no time left to watch.", state.timeUp?.message)
            // Nothing ends until OK.
            assertEquals(emptyList<String>(), clock.ended)
            state.timeUp?.onOk?.invoke()
            while (navigator.calls.isEmpty()) awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(listOf("Time's up. There's no time left to watch."), clock.ended)
        assertEquals(listOf(GoTo(Accounts)), navigator.calls)
    }
}
