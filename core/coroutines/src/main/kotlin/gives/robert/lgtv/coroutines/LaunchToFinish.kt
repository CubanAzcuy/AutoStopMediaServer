package gives.robert.lgtv.coroutines

import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.DelicateCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Starts a save that always finishes, even when this scope is cancelled right after (signing out
 * straight after playing must still save where it stopped). Everything else should use `launch`.
 */
@OptIn(DelicateCoroutinesApi::class)
fun CoroutineScope.launchToFinish(context: CoroutineContext = EmptyCoroutineContext, block: suspend CoroutineScope.() -> Unit): Job =
    launch(context, start = CoroutineStart.ATOMIC) { withContext(NonCancellable, block) }
