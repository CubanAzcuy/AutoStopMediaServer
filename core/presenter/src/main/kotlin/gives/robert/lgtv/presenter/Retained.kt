package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.NavEntryDecorator

/**
 * Values kept for one back-stack entry while it's on the stack, even while another screen covers
 * it. Dropped when the entry is popped: anything [AutoCloseable] in it is closed then ([close]).
 * Kept in memory only (not across process death).
 *
 * Presenters keep their state here with [rememberRetained]. Screens get a store from
 * [rememberRetainedNavEntryDecorator] through [LocalRetainedStore].
 */
class RetainedStore : AutoCloseable {
    private val values = mutableMapOf<String, Any>()

    @Suppress("UNCHECKED_CAST")
    fun <V : Any> getOrPut(key: String, create: () -> V): V = values.getOrPut(key, create) as V

    /** The entry is gone: closes what's kept (nested entries' stores too) and forgets it all. */
    override fun close() {
        val kept = values.values.toList()
        values.clear()
        kept.forEach { value -> (value as? AutoCloseable)?.close() }
    }
}

/** The stores of one NavDisplay's entries, by content key; closed with the entry it's inside. */
private class EntryStores : AutoCloseable {
    private val stores = mutableMapOf<Any, RetainedStore>()

    fun of(contentKey: Any): RetainedStore = stores.getOrPut(contentKey) { RetainedStore() }

    fun drop(contentKey: Any) {
        stores.remove(contentKey)?.close()
    }

    override fun close() {
        val open = stores.values.toList()
        stores.clear()
        open.forEach(RetainedStore::close)
    }
}

/** Holds the app's outermost [RetainedStore] across configuration changes. */
class RetainedRoot : ViewModel() {
    val store = RetainedStore()

    override fun onCleared() = store.close()
}

/**
 * [content] with the activity's own [RetainedStore], so everything kept inside (every screen on the
 * stack) survives a configuration change. Put it around the app's NavDisplay.
 */
@Composable
fun RetainedAcrossConfigurationChanges(content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalRetainedStore provides viewModel { RetainedRoot() }.store, content = content)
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
        parent?.getOrPut("nav:$name") { EntryStores() } ?: EntryStores()
    }
    return remember(stores) {
        NavEntryDecorator(
            onPop = stores::drop,
            decorate = { entry ->
                val store = stores.of(entry.contentKey)
                CompositionLocalProvider(LocalRetainedStore provides store) { entry.Content() }
            },
        )
    }
}

/**
 * [content] with a [RetainedStore] of its own for [owner] (the signed-in session): everything kept
 * inside (screen states, nested back stacks) belongs to that owner. A different owner starts empty
 * and the last one's is closed, so a screen never comes back showing another account's state,
 * even when its back-stack entry is the same (`Main()` after switching account).
 */
@Composable
fun RetainedFor(owner: Any, content: @Composable () -> Unit) {
    val parent = LocalRetainedStore.current
    val store = remember(parent, owner) {
        val slot = parent?.getOrPut("owned") { OwnedStore() } ?: OwnedStore()
        slot.of(owner)
    }
    CompositionLocalProvider(LocalRetainedStore provides store, content = content)
}

/** The one store an entry keeps, for its current owner. */
private class OwnedStore : AutoCloseable {
    private var owner: Any? = null
    private var store = RetainedStore()

    fun of(newOwner: Any): RetainedStore {
        if (owner !== newOwner) {
            store.close()
            owner = newOwner
            store = RetainedStore()
        }
        return store
    }

    override fun close() = store.close()
}
