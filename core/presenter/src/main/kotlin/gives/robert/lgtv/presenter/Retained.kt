package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.navigation3.runtime.NavEntryDecorator

/**
 * Values kept for one back-stack entry while it's on the stack, even while another screen covers
 * it. Dropped when the entry is popped. Kept in memory only (not across process death).
 *
 * [StatefulPresenter] keeps its internal state here, so coming back to a screen shows it as it was
 * left. Screens get one from [rememberRetainedNavEntryDecorator] through [LocalRetainedStore].
 */
class RetainedStore internal constructor() {
    private val values = mutableMapOf<String, Any?>()

    @Suppress("UNCHECKED_CAST")
    operator fun <V> get(key: String): V? = values[key] as V?

    operator fun set(key: String, value: Any?) {
        values[key] = value
    }

    @Suppress("UNCHECKED_CAST")
    fun <V> getOrPut(key: String, create: () -> V): V = values.getOrPut(key, create) as V
}

/** The [RetainedStore] of the back-stack entry being shown, or null outside a decorated NavDisplay. */
val LocalRetainedStore = staticCompositionLocalOf<RetainedStore?> { null }

/**
 * Gives every entry of a NavDisplay its own [RetainedStore], kept until the entry is popped:
 *
 * ```
 * NavDisplay(
 *     backStack = stack,
 *     entryDecorators = listOf(rememberSaveableStateHolderNavEntryDecorator(), rememberRetainedNavEntryDecorator()),
 *     …
 * )
 * ```
 *
 * Nests to any depth: a NavDisplay inside an entry keeps its entries' stores in that entry's store,
 * so they survive while the outer entry is covered and go away when it's popped. [name] tells
 * apart two NavDisplays inside the same entry.
 */
@Composable
fun <T : Any> rememberRetainedNavEntryDecorator(name: String = "entries"): NavEntryDecorator<T> {
    val parent = LocalRetainedStore.current
    val stores = remember(parent, name) {
        parent?.getOrPut("nav:$name") { mutableMapOf<Any, RetainedStore>() } ?: mutableMapOf()
    }
    return remember(stores) {
        NavEntryDecorator(
            onPop = { contentKey -> stores.remove(contentKey) },
            decorate = { entry ->
                val store = stores.getOrPut(entry.contentKey) { RetainedStore() }
                CompositionLocalProvider(LocalRetainedStore provides store) { entry.Content() }
            },
        )
    }
}

/**
 * [content] with a [RetainedStore] of its own for [owner] (the signed-in session): everything kept
 * inside (screen states, nested back stacks) belongs to that owner. A different owner starts empty
 * and the last one's is dropped, so a screen never comes back showing another account's state,
 * even when its back-stack entry is the same (`Main()` after switching account).
 */
@Composable
fun RetainedFor(owner: Any, content: @Composable () -> Unit) {
    val parent = LocalRetainedStore.current
    val store = remember(parent, owner) {
        val slot = parent?.getOrPut("owned") { OwnedStore() } ?: OwnedStore()
        if (slot.owner !== owner) {
            slot.owner = owner
            slot.store = RetainedStore()
        }
        slot.store
    }
    CompositionLocalProvider(LocalRetainedStore provides store, content = content)
}

/** The one store an entry keeps for its current [owner]. */
private class OwnedStore {
    var owner: Any? = null
    var store: RetainedStore = RetainedStore()
}
