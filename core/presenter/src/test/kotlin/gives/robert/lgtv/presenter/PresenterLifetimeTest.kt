package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.navigation3.runtime.NavKey
import app.cash.turbine.test
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.testing.TestEntry
import gives.robert.lgtv.testing.presenterFlow
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** What lives how long: kept state, loads, watchers and the entry's scope. */
class PresenterLifetimeTest {
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    private data class CounterState(val count: Int, val loaded: Boolean) : UiState

    private sealed interface CounterEvent : UiEvent {
        data object Add : CounterEvent
        data object StartJob : CounterEvent
        data class Watch(val what: String?) : CounterEvent
    }

    /** One of everything: a kept count, a load, a visit counter, a watcher and a job. */
    private class CounterPresenter(private val load: suspend () -> Unit = {}) : Presenter<CounterEvent, CounterState> {
        var visits = 0
        var loads = 0
        var job: Job? = null
        val resource = Resource()
        val watching = mutableListOf<String>()

        class Resource : AutoCloseable {
            var closed = false
            override fun close() {
                closed = true
            }
        }

        @Composable
        override fun present(key: NavKey?, navigator: Navigator): Screen<CounterState, CounterEvent> {
            var count by rememberRetained { mutableIntStateOf(0) }
            var loaded by rememberRetained { mutableStateOf(false) }
            var watched by rememberRetained { mutableStateOf<List<String>>(emptyList()) }
            rememberRetained { resource }
            val scope = rememberRetainedScope()

            StartedEffect { visits++ }
            StartedOnceEffect {
                loads++
                load()
                loaded = true
            }
            WhileSetEffect(watched.firstOrNull()) { what ->
                watching += what
                try {
                    awaitCancellation()
                } finally {
                    watching -= what
                }
            }

            val eventSink = rememberEventSink<CounterEvent> { event ->
                when (event) {
                    CounterEvent.Add -> count++
                    CounterEvent.StartJob -> job = scope.launch { awaitCancellation() }
                    is CounterEvent.Watch -> watched = listOfNotNull(event.what)
                }
            }
            return Screen(CounterState(count, loaded), eventSink)
        }
    }

    @Test
    fun stateIsKeptAndTheFirstFrameBackIsAlreadyIt() = runTest {
        val entry = TestEntry()
        val presenter = CounterPresenter()
        presenterFlow(presenter, RecordingNavigator(), entry = entry).test {
            var screen = awaitItem()
            screen.eventSink(CounterEvent.Add)
            while (screen.state != CounterState(count = 1, loaded = true)) screen = awaitItem()
            cancelAndIgnoreRemainingEvents()
        }
        // Another presenter instance, as after leaving the composition or a configuration change.
        val next = CounterPresenter()
        presenterFlow(next, RecordingNavigator(), entry = entry).test {
            assertEquals(CounterState(count = 1, loaded = true), awaitItem().state)
            cancelAndIgnoreRemainingEvents()
        }
        assertEquals(0, next.loads)
        assertEquals(1, next.visits)
    }

    @Test
    fun aLoadCutOffHalfWayRunsAgainAndAFinishedOneDoesNot() = runTest {
        val entry = TestEntry()
        val answer = CompletableDeferred<Unit>()
        val presenter = CounterPresenter { answer.await() }
        presenterFlow(presenter, RecordingNavigator(), entry = entry).test {
            assertFalse(awaitItem().state.loaded)
            entry.cover()
            answer.complete(Unit)
            expectNoEvents()
            entry.show()
            assertTrue(awaitItem().state.loaded)
            assertEquals(2, presenter.loads)

            entry.cover()
            entry.show()
            assertEquals(2, presenter.loads)
            assertEquals(3, presenter.visits)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun aWatcherStopsWhenCoveredWhenItsValueGoesAndStartsOverWhenItChanges() = runTest {
        val entry = TestEntry()
        val presenter = CounterPresenter()
        presenterFlow(presenter, RecordingNavigator(), entry = entry).test {
            val sink = awaitItem().eventSink
            sink(CounterEvent.Watch("a"))
            testScheduler.runCurrent()
            assertEquals(listOf("a"), presenter.watching)
            sink(CounterEvent.Watch("b"))
            testScheduler.runCurrent()
            assertEquals(listOf("b"), presenter.watching)
            entry.cover()
            assertEquals(emptyList<String>(), presenter.watching)
            entry.show()
            testScheduler.runCurrent()
            assertEquals(listOf("b"), presenter.watching)
            sink(CounterEvent.Watch(null))
            testScheduler.runCurrent()
            assertEquals(emptyList<String>(), presenter.watching)
            cancelAndIgnoreRemainingEvents()
        }
    }

    @Test
    fun theEntrysJobSurvivesLeavingAndStopsWhenPopped() = runTest {
        val entry = TestEntry()
        val presenter = CounterPresenter()
        presenterFlow(presenter, RecordingNavigator(), entry = entry).test {
            awaitItem().eventSink(CounterEvent.StartJob)
            cancelAndIgnoreRemainingEvents()
        }
        entry.cover()
        assertTrue(checkNotNull(presenter.job).isActive)
        assertFalse(presenter.resource.closed)

        entry.pop()
        assertTrue(checkNotNull(presenter.job).isCancelled)
        assertTrue(presenter.resource.closed)
    }

    @Test
    fun theSinkIsTheSameOneInEveryState() = runTest {
        presenterFlow(CounterPresenter(), RecordingNavigator()).test {
            val first = awaitItem()
            first.eventSink(CounterEvent.Add)
            var next = awaitItem()
            while (next.state.count == 0) next = awaitItem()
            assertSame(first.eventSink, next.eventSink)
            cancelAndIgnoreRemainingEvents()
        }
    }
}
