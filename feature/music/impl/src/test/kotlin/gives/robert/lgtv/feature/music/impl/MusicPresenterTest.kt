package gives.robert.lgtv.feature.music.impl

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.presenter.Presenter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class MusicPresenterTest {

    // updateInternal applies on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()
    @Test
    fun startLoadsScreen() = runTest {
        val presenter = MusicPresenter()
        val events = Channel<MusicEvent>(Channel.UNLIMITED)
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), RecordingNavigator()) }.test {
            val first = awaitItem()
            assertEquals("Music", first.title)
            // onStart's load marks it opened, without any event from the screen.
            var state = first
            while (!state.opened) state = awaitItem()
            assertTrue(state.opened)
            cancelAndIgnoreRemainingEvents()
        }
    }
}
