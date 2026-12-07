package gives.robert.lgtv.feature.start.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.feature.start.api.StartDestination
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.storage.api.ServerStore

/**
 * The checks run while the start screen animates (saved servers, a still-valid session, ...).
 * It returns where the app should go next. [StartPresenter] waits for it and for the animation.
 */
fun interface StartupCheck {
    suspend fun destination(): StartDestination
}

/**
 * Where to go from what's saved:
 * 1. a saved user (the last one used) → start their session and go to Home, as them
 * 2. saved servers but no user → SelectServer (the accounts list)
 * 3. nothing saved → AddServer
 *
 * It doesn't ask the server first, so the app opens straight away even offline. If the saved
 * token was revoked, the first call in Main gets a 401, which ends the session and shows that
 * server's users (SignInManager.rejected). A storage failure falls back to AddServer rather than getting stuck.
 */
@ContributesBinding(AppScope::class)
@Inject
class SavedSessionCheck(
    private val store: ServerStore,
    private val signInManager: SignInManager,
) : StartupCheck {
    override suspend fun destination(): StartDestination {
        if (signInManager.resumeLastSession()) return StartDestination.Home
        val hasServers = runCatching { store.hasServers() }.getOrDefault(false)
        return if (hasServers) StartDestination.SelectServer else StartDestination.AddServer
    }
}
