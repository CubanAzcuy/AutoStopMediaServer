package gives.robert.lgtv.presenter

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import app.cash.turbine.test
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

class RetainedForTest {
    @Before
    fun setMain() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun anotherOwnerStartsEmptyAndTheSameOneKeepsItsState() = runTest {
        val entryStore = RetainedStore()
        val owner = MutableStateFlow<Any>("owner's session")
        // What the content saw last, recorded outside the composition.
        val seen = arrayOfNulls<RetainedStore>(1)
        moleculeFlow(RecompositionMode.Immediate) {
            val current by owner.collectAsState()
            CompositionLocalProvider(LocalRetainedStore provides entryStore) {
                RetainedFor(current) { seen[0] = LocalRetainedStore.current }
            }
            current
        }.test {
            assertEquals("owner's session", awaitItem())
            val owners = checkNotNull(seen[0])
            assertEquals("the owner's Home, with 1917", owners.getOrPut("ui:Home") { "the owner's Home, with 1917" })

            owner.value = "sub account's session"
            assertEquals("sub account's session", awaitItem())
            assertEquals("a new Home", checkNotNull(seen[0]).getOrPut("ui:Home") { "a new Home" })
            cancelAndIgnoreRemainingEvents()
        }
    }
}
