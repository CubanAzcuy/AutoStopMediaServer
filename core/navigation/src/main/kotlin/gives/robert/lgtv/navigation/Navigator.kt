package gives.robert.lgtv.navigation

import androidx.navigation3.runtime.NavKey

/**
 * Moves between screens. Presenters get one in `present(events, navigator)` and call it when an
 * event means "go somewhere": the screen sends `SettingsClicked`, the presenter calls
 * `navigator.push(Settings)`.
 *
 * Destinations are the [NavKey]s in each feature's `api` module, so a feature can open another
 * without depending on its implementation. The app's back stack implements this (BackStackNavigator).
 * Call it from the main thread (presenter effects already run there).
 */
interface Navigator {
    /** Adds [destination] on top. Back returns to the current screen. */
    fun push(destination: NavKey)

    /**
     * Replaces the whole stack: [root] becomes the bottom, so Back can't go past it, with [above]
     * on top in order. `goTo(ServerSelect())` makes the server list the root; `goTo(ServerSelect(baseUrl), Main())`
     * opens Main with that server's users behind it.
     */
    fun goTo(root: NavKey, vararg above: NavKey)

    /** Leaves the current screen. Does nothing on the last one. */
    fun back()
}

/** A [Navigator] that does nothing. For previews, screenshot tests, and presenters that never navigate. */
object NoOpNavigator : Navigator {
    override fun push(destination: NavKey) = Unit
    override fun goTo(root: NavKey, vararg above: NavKey) = Unit
    override fun back() = Unit
}

/** Records every call, for presenter tests: `assertEquals(listOf(Push(Settings)), navigator.calls)`. */
class RecordingNavigator : Navigator {
    sealed interface Call {
        data class Push(val destination: NavKey) : Call
        data class GoTo(val root: NavKey, val above: List<NavKey> = emptyList()) : Call
        data object Back : Call
    }

    val calls = mutableListOf<Call>()

    override fun push(destination: NavKey) { calls += Call.Push(destination) }
    override fun goTo(root: NavKey, vararg above: NavKey) { calls += Call.GoTo(root, above.toList()) }
    override fun back() { calls += Call.Back }
}
