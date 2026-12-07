package gives.robert.lgtv.feature.start.impl

import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.ReceiveTurbine
import app.cash.turbine.test
import gives.robert.lgtv.ai.api.ModelStatus
import gives.robert.lgtv.feature.start.api.StartDestination
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.testing.FakeLanguageModel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test
import kotlin.time.Duration.Companion.milliseconds

class StartPresenterTest {

    // updateInternal applies on Dispatchers.Main; unit tests have no Android main thread.
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private fun run(presenter: StartPresenter, events: Channel<StartEvent> = Channel(Channel.UNLIMITED)) =
        moleculeFlow(RecompositionMode.Immediate) { presenter.present(events.receiveAsFlow(), RecordingNavigator()) }

    /** Skips the many per-character states until [done] holds. */
    private suspend fun ReceiveTurbine<StartState>.awaitUntil(done: (StartState) -> Boolean): StartState {
        while (true) {
            val state = awaitItem()
            if (done(state)) return state
        }
    }

    @Test
    fun `fast check waits for the animation`() = runTest {
        run(StartPresenter(model = FakeLanguageModel(reply = "ready"), check = { StartDestination.Home }, timeSource = testScheduler.timeSource)).test {
            // The check returns at once, but no destination until every line is typed.
            val beforeEnd = awaitUntil { it.lines.isNotEmpty() && it.done == 1 }
            assertNull(beforeEnd.destination)
            val end = awaitUntil { it.destination != null }
            assertEquals(StartDestination.Home, end.destination)
            assertEquals(end.lines.size, end.done)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun `slow check holds the destination after the animation ends`() = runTest {
        val result = CompletableDeferred<StartDestination>()
        run(StartPresenter(model = FakeLanguageModel(reply = "ready"), check = { result.await() }, timeSource = testScheduler.timeSource)).test {
            val typedOut = awaitUntil { it.lines.isNotEmpty() && it.done == it.lines.size }
            assertNull(typedOut.destination)
            result.complete(StartDestination.SelectServer)
            assertEquals(StartDestination.SelectServer, awaitUntil { it.destination != null }.destination)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun `skip finishes the animation but still waits for the check`() = runTest {
        val result = CompletableDeferred<StartDestination>()
        val events = Channel<StartEvent>(Channel.UNLIMITED)
        run(StartPresenter(model = FakeLanguageModel(reply = "ready"), check = { result.await() }, timeSource = testScheduler.timeSource), events).test {
            awaitUntil { it.lines.isNotEmpty() }
            events.send(StartEvent.Skip)
            val skipped = awaitUntil { it.done == it.lines.size }
            assertNull(skipped.destination)
            result.complete(StartDestination.AddServer)
            assertEquals(StartDestination.AddServer, awaitUntil { it.destination != null }.destination)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun `it waits for the model download, showing it, and OK carries on`() = runTest {
        val model = FakeLanguageModel(reply = null, initialStatus = ModelStatus.Downloading(0.42f))
        val events = Channel<StartEvent>(Channel.UNLIMITED)
        run(StartPresenter(model = model, check = { StartDestination.Home }, timeSource = testScheduler.timeSource), events).test {
            val waiting = awaitUntil { it.download != null }
            assertEquals(1, model.downloads)
            assertNull(waiting.destination)
            assertEquals(0.42f, waiting.download!!.fraction)
            events.send(StartEvent.Skip)
            assertEquals(StartDestination.Home, awaitUntil { it.destination != null }.destination)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun `a finished download lets it go on by itself`() = runTest {
        val model = FakeLanguageModel(reply = null, initialStatus = ModelStatus.Downloading(0.9f))
        run(StartPresenter(model = model, check = { StartDestination.Home }, timeSource = testScheduler.timeSource)).test {
            awaitUntil { it.download != null }
            model.status.value = ModelStatus.Downloaded
            assertEquals(StartDestination.Home, awaitUntil { it.destination != null }.destination)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun `a failing check falls back to adding a server`() = runTest {
        run(StartPresenter(model = FakeLanguageModel(reply = "ready"), check = { error("no network") }, timeSource = testScheduler.timeSource)).test {
            assertEquals(StartDestination.AddServer, awaitUntil { it.destination != null }.destination)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun `the animation takes its timeline, not longer`() = runTest {
        val timing = BootTiming()
        run(StartPresenter(model = FakeLanguageModel(reply = "ready"), check = { StartDestination.Home }, timing = timing, timeSource = testScheduler.timeSource)).test {
            val first = awaitUntil { it.lines.isNotEmpty() }
            val total = timing.total(first.lines)
            awaitUntil { it.destination != null }
            // Ends within one frame of the timeline.
            val took = testScheduler.currentTime.milliseconds
            assert(took in total..total + 16.milliseconds) { "took $took, timeline $total" }
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun `boot log is six different lines then ready`() {
        val lines = BootLines.pick()
        assertEquals(7, lines.size)
        assertEquals(6, lines.dropLast(1).toSet().size)
        assertEquals(BootLines.LAST, lines.last())
    }
}
