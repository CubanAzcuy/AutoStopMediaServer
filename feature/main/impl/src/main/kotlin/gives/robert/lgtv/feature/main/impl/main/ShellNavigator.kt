package gives.robert.lgtv.feature.main.impl.main

import androidx.navigation3.runtime.NavKey
import gives.robert.lgtv.navigation.Navigator

/**
 * The navigator inside Main. Screens inside the shell ([inside]) go on the shell's own stack
 * ([inner]), under the one top bar; anything else (Settings, server select, …) goes to the app's
 * stack ([outer]), over or instead of Main. Presenters don't need to know which is which.
 *
 * Back pops the shell's stack until only its first screen is left, then leaves Main.
 */
class ShellNavigator(
    private val inner: MutableList<NavKey>,
    private val outer: Navigator,
    private val inside: (NavKey) -> Boolean,
) : Navigator {

    override fun push(destination: NavKey) {
        if (inside(destination)) inner.add(destination) else outer.push(destination)
    }

    override fun goTo(root: NavKey, vararg above: NavKey) {
        if (inside(root)) {
            inner.clear()
            inner.add(root)
            inner.addAll(above)
        } else {
            outer.goTo(root, *above)
        }
    }

    override fun back() {
        if (inner.size > 1) inner.removeAt(inner.lastIndex) else outer.back()
    }
}
