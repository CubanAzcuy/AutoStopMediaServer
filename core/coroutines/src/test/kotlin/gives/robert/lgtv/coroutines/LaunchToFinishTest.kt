package gives.robert.lgtv.coroutines

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class LaunchToFinishTest {
    @Test
    fun aSaveFinishesWhetherTheScopeIsCancelledBeforeOrWhileItRuns() = runTest {
        val scope = CoroutineScope(SupervisorJob() + StandardTestDispatcher(testScheduler))
        val saved = mutableListOf<String>()
        val answer = CompletableDeferred<Unit>()
        scope.launchToFinish {
            answer.await()
            saved += "running"
        }
        testScheduler.runCurrent()
        scope.launchToFinish { saved += "not started" }
        scope.cancel()
        scope.launchToFinish { saved += "after" }
        answer.complete(Unit)
        testScheduler.runCurrent()
        assertEquals(setOf("running", "not started", "after"), saved.toSet())
    }
}
