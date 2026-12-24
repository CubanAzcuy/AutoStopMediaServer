package gives.robert.lgtv.sdk.session

import dev.zacsweers.metro.ContributesTo
import dev.zacsweers.metro.Provides
import dev.zacsweers.metro.Qualifier
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.coroutines.AppDispatchers
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob

/**
 * The scope that lives as long as the signed-in user's session: [SignInManager] cancels it when they
 * sign out, switch account or the server rejects them. A save that must land even then uses
 * [gives.robert.lgtv.coroutines.launchToFinish] in it.
 */
@Qualifier
annotation class SessionCoroutineScope

@ContributesTo(SessionScope::class)
interface SessionCoroutineScopeProviders {
    @Provides
    @SingleIn(SessionScope::class)
    @SessionCoroutineScope
    fun sessionScope(dispatchers: AppDispatchers): CoroutineScope = CoroutineScope(SupervisorJob() + dispatchers.default)
}
