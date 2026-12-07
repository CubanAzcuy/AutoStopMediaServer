package gives.robert.lgtv.feature.main.impl.main

import androidx.navigation3.runtime.NavKey
import gives.robert.lgtv.feature.home.api.Home
import gives.robert.lgtv.feature.movies.api.Movies
import gives.robert.lgtv.navigation.RecordingNavigator
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Back
import gives.robert.lgtv.navigation.RecordingNavigator.Call.GoTo
import gives.robert.lgtv.navigation.RecordingNavigator.Call.Push
import org.junit.Assert.assertEquals
import org.junit.Test

class ShellNavigatorTest {
    private data object Outside : NavKey

    private val stack = mutableListOf<NavKey>(Home)
    private val outer = RecordingNavigator()
    private val shell = ShellNavigator(stack, outer, inside = { it.isMainTab() })

    @Test
    fun tabsReplaceTheShellStackWithoutHistory() {
        shell.goTo(Movies)
        assertEquals(listOf<NavKey>(Movies), stack)
        assertEquals(emptyList<RecordingNavigator.Call>(), outer.calls)
    }

    @Test
    fun otherDestinationsGoToTheAppStack() {
        shell.push(Outside)
        shell.goTo(Outside, Home)
        assertEquals(listOf(Push(Outside), GoTo(Outside, listOf(Home))), outer.calls)
        assertEquals(listOf<NavKey>(Home), stack)
    }

    @Test
    fun backPopsTheShellThenLeavesMain() {
        shell.push(Movies)
        shell.back()
        assertEquals(listOf<NavKey>(Home), stack)
        assertEquals(emptyList<RecordingNavigator.Call>(), outer.calls)

        shell.back()
        assertEquals(listOf(Back), outer.calls)
    }
}
