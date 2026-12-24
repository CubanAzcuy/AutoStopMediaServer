package gives.robert.lgtv.coroutines

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.SingleIn
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers

/**
 * The threads work runs on, injected so tests can pass their own. Presenters stay on the main
 * thread; repositories go to [io] for the disk and network, use cases to [default] for heavy lists.
 */
interface AppDispatchers {
    val main: CoroutineDispatcher
    val io: CoroutineDispatcher
    val default: CoroutineDispatcher
}

@ContributesBinding(AppScope::class)
@SingleIn(AppScope::class)
@Inject
class RealAppDispatchers : AppDispatchers {
    override val main: CoroutineDispatcher get() = Dispatchers.Main.immediate
    override val io: CoroutineDispatcher = Dispatchers.IO
    override val default: CoroutineDispatcher = Dispatchers.Default
}
