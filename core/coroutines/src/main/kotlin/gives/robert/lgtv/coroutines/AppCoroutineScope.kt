package gives.robert.lgtv.coroutines

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesTo
import dev.zacsweers.metro.Provides
import dev.zacsweers.metro.Qualifier
import dev.zacsweers.metro.SingleIn
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob

/** The scope that lives as long as the app: for work that outlives screens and sign-outs. */
@Qualifier
annotation class AppCoroutineScope

@ContributesTo(AppScope::class)
interface AppCoroutineScopeProviders {
    @Provides
    @SingleIn(AppScope::class)
    @AppCoroutineScope
    fun appScope(dispatchers: AppDispatchers): CoroutineScope = CoroutineScope(SupervisorJob() + dispatchers.default)
}
