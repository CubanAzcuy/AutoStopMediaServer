package gives.robert.lgtv.navigation

import androidx.navigation3.runtime.NavKey

/**
 * The app's navigator, over the Navigation3 back stack. Screens never touch the back stack
 * directly; they ask the navigator to move. Who's signed in lives in the session graph (SignInManager), not here.
 */
class BackStackNavigator(private val backStack: MutableList<NavKey>) : Navigator {

    /** Replaces the whole stack: [root] at the bottom, [above] on top of it. */
    override fun goTo(root: NavKey, vararg above: NavKey) {
        backStack.clear()
        backStack.add(root)
        backStack.addAll(above)
    }

    /** Adds a screen on top, for flows like "Add server" that return to where they came from. */
    override fun push(destination: NavKey) {
        backStack.add(destination)
    }

    override fun back() {
        if (backStack.size > 1) backStack.removeLastOrNull()
    }
}
