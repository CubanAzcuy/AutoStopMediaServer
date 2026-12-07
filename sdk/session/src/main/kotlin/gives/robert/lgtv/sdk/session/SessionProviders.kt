package gives.robert.lgtv.sdk.session

import dev.zacsweers.metro.ContributesTo
import dev.zacsweers.metro.Provides
import dev.zacsweers.metro.SingleIn
import gives.robert.lgtv.sdk.api.user.UserApi

/**
 * The signed-in user's [UserApi], made from the [AccountSession] the graph was started with: the
 * right server type, bound to this session (no Session parameters). A 401 from any call ends the
 * session ([SignInManager.rejected]). The library (LibraryApi) is data/library's: it applies the
 * account's age limit and keeps its favourites.
 */
@ContributesTo(SessionScope::class)
interface SessionProviders {

    @Provides
    @SingleIn(SessionScope::class)
    fun users(active: AccountSession, apis: MediaApis, signInManager: SignInManager): UserApi {
        val server = apis.users(active.kind, { active.session }, onUnauthorized = { signInManager.rejected(active) })
        return SwitchingUserApi(server, active, signInManager)
    }
}
