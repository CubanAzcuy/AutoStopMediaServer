package gives.robert.lgtv.data.account.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.data.account.api.AccountRepository
import gives.robert.lgtv.data.account.api.ServerAccounts
import gives.robert.lgtv.data.account.api.SignInResult
import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.data.account.api.UserAccount
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import kotlin.time.Duration
import kotlin.time.Clock

/** [AccountRepository] on the saved servers and the PIN rows; PINs checked with [PinHasher]. */
@ContributesBinding(AppScope::class)
@Inject
class DefaultAccountRepository(
    private val servers: ServerStore,
    private val locks: AccountLockStore,
    private val signInManager: SignInManager,
    private val clock: Clock = Clock.System,
) : AccountRepository {

    override suspend fun accounts(): List<ServerAccounts> = servers.servers().map { server ->
        ServerAccounts(
            server = server,
            users = servers.users(server.baseUrl).map { user ->
                UserAccount(
                    user = user,
                    hasPin = locks.pin(server.baseUrl, user.userId) != null,
                    subAccounts = locks.subAccounts(server.baseUrl, user.userId).map { stored -> stored.toSubAccount() },
                )
            },
        )
    }

    override suspend fun signIn(server: SavedServer, user: SavedUser, subAccount: SubAccount?, pin: String?, allowance: Duration?): SignInResult {
        val saved = if (subAccount != null) locks.subAccount(subAccount.id)?.pin else locks.pin(server.baseUrl, user.userId)
        if (saved != null || subAccount != null) {
            if (pin == null) return SignInResult.PinNeeded
            if (saved == null || !PinHasher.matches(pin, saved.salt, saved.hash)) return SignInResult.WrongPin
        }
        if (subAccount?.timed == true && allowance == null) return SignInResult.TimeNeeded
        servers.touchUser(baseUrl = server.baseUrl, userId = user.userId)
        val owner = PrimaryAccountOwner(server, user)
        if (subAccount == null) {
            signInManager.signIn(owner)
        } else {
            locks.touchSubAccount(subAccount.id, clock.now().toEpochMilliseconds())
            val profile = SubProfile(subAccount.id, subAccount.name, subAccount.maxAge, subAccount.look, subAccount.timed, allowance.takeIf { subAccount.timed })
            signInManager.signIn(SubAccountSession(owner, profile))
        }
        return SignInResult.SignedIn
    }
}
