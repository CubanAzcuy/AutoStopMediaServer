package gives.robert.lgtv.presenter

import androidx.compose.runtime.Composable
import androidx.compose.runtime.currentCompositeKeyHashCode
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel

/**
 * Like `remember`, but kept in the back-stack entry's [RetainedStore]: it's still there after
 * another screen covered this one, a tab switch or a configuration change, and gone once the entry
 * is popped. An [AutoCloseable] value is closed then (or when [inputs] change and it's made again).
 *
 * ```
 * var query by rememberRetained { mutableStateOf("") }
 * ```
 * Outside an entry (a preview, a test without a store) it's a plain `remember`.
 *
 * It's found again by where it's called from, like `rememberSaveable`. In a loop, give each round a
 * `key(…)`, or they share one value.
 */
@Composable
fun <T : Any> rememberRetained(vararg inputs: Any?, init: () -> T): T {
    val store = LocalRetainedStore.current ?: return remember(*inputs) { init() }
    val slot = "retained:$currentCompositeKeyHashCode"
    val current = inputs.toList()
    val kept = remember(store, slot) { store.getOrPut(slot) { Retained(current, init()) } }
    if (kept.inputs != current) {
        (kept.value as? AutoCloseable)?.close()
        kept.inputs = current
        kept.value = init()
    }
    @Suppress("UNCHECKED_CAST")
    return kept.value as T
}

/** A kept value and the inputs it was made with. */
private class Retained(var inputs: List<Any?>, var value: Any) : AutoCloseable {
    override fun close() {
        (value as? AutoCloseable)?.close()
    }
}

/**
 * A scope for work this screen starts that shouldn't die when it's covered or the configuration
 * changes: only popping the entry cancels it. For a save that must finish even after Back, use the
 * repository's session or app scope instead.
 */
@Composable
fun rememberRetainedScope(): CoroutineScope {
    val store = LocalRetainedStore.current ?: return rememberCoroutineScope()
    return remember(store) {
        store.getOrPut("entry:scope") { EntryScope(CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)) }
    }.scope
}

private class EntryScope(val scope: CoroutineScope) : AutoCloseable {
    override fun close() = scope.cancel()
}
