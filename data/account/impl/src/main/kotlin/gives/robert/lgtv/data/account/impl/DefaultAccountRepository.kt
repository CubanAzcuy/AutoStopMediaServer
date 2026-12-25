package gives.robert.lgtv.data.account.impl

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.data.account.api.AccountRepository
import gives.robert.lgtv.data.account.api.ParentPinCheck
import gives.robert.lgtv.data.account.api.ServerAccounts
import gives.robert.lgtv.data.account.api.SignInResult
import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.data.account.api.UserAccount
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.SubProfile
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.storage.api.ServerStore
import kotlin.time.Duration
import kotlin.time.Clock

/** [AccountRepository] on the saved servers and the PIN rows; PINs checked with [PinHasher], guesses slowed by [PinAttempts]. */
@ContributesBinding(AppScope::class)
@Inject
class DefaultAccountRepository(
    private val servers: ServerStore,
    private val locks: AccountLockStore,
    private val signInManager: SignInManager,
    private val pinAttempts: PinAttempts,
    private val clock: Clock = Clock.System,
) : AccountRepository {

    companion object {
        /** Whose wrong tries a parent's PIN counts against when nobody is being signed in. */
        private val PARENT_PIN_TRIES = AccountKey(baseUrl = "", accountId = "parent-pin")
    }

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
            if (saved == null) return SignInResult.WrongPin
            val accountId = if (subAccount != null) SubAccountSession.accountIdOf(subAccount.id) else user.userId
            when (val attempt = pinAttempts.attempt(AccountKey(server.baseUrl, accountId)) { PinHasher.matches(pin, saved.salt, saved.hash) }) {
                PinAttempt.Right -> Unit
                PinAttempt.Wrong -> return SignInResult.WrongPin
                is PinAttempt.Locked -> return SignInResult.LockedOut(attempt.wait)
            }
        } else {
            when (val check = checkParentPin(pin, signingInAs = user)) {
                ParentPinCheck.Passed -> Unit
                ParentPinCheck.Needed -> return SignInResult.ParentPinNeeded
                ParentPinCheck.Wrong -> return SignInResult.WrongPin
                is ParentPinCheck.LockedOut -> return SignInResult.LockedOut(check.wait)
            }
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

    override suspend fun checkParentPin(pin: String?, signingInAs: SavedUser?): ParentPinCheck {
        val parents = parents()
        if (parents.isEmpty()) return ParentPinCheck.Passed
        if (pin == null) return ParentPinCheck.Needed
        val parentPins = parents.mapNotNull { parent -> locks.pin(parent.baseUrl, parent.userId) }
        val account = signingInAs?.let { user -> AccountKey(user.baseUrl, user.userId) } ?: PARENT_PIN_TRIES
        return when (val attempt = pinAttempts.attempt(account) { parentPins.any { saved -> PinHasher.matches(pin, saved.salt, saved.hash) } }) {
            PinAttempt.Right -> ParentPinCheck.Passed
            PinAttempt.Wrong -> ParentPinCheck.Wrong
            is PinAttempt.Locked -> ParentPinCheck.LockedOut(attempt.wait)
        }
    }

    /** The saved users, on any saved server, who have sub accounts. None: this TV has no child profiles. */
    private suspend fun parents(): List<SavedUser> = servers.servers()
        .flatMap { server -> servers.users(server.baseUrl) }
        .filter { user -> locks.subAccounts(user.baseUrl, user.userId).isNotEmpty() }
}
