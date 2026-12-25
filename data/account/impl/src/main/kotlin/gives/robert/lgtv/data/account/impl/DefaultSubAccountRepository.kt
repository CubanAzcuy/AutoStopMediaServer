package gives.robert.lgtv.data.account.impl

import dev.zacsweers.metro.ContributesBinding
import dev.zacsweers.metro.Inject
import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.data.account.api.SubAccountRepository
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.storage.api.AccountLockStore
import gives.robert.lgtv.storage.api.StoredPin
import gives.robert.lgtv.storage.api.StoredSubAccount
import java.util.UUID
import kotlin.time.Clock
import kotlin.time.Duration

/** [SubAccountRepository] for the signed-in session's owner; PINs hashed with [PinHasher]. */
@ContributesBinding(SessionScope::class)
@Inject
class DefaultSubAccountRepository(
    private val active: AccountSession,
    private val locks: AccountLockStore,
    /** The owner's PIN is guessed against the same count here as at sign-in. */
    private val pinAttempts: PinAttempts,
    private val clock: Clock = Clock.System,
) : SubAccountRepository {

    override val canManage: Boolean get() = active is PrimaryAccountOwner && active.user != null

    private val baseUrl get() = active.baseUrl

    /** The owner's user id; fails in a sub account's session. */
    private val ownerId: String
        get() {
            check(canManage) { "only the primary account owner manages PINs and sub accounts" }
            return checkNotNull(active.user).id
        }

    override suspend fun hasPin(): Boolean = canManage && locks.pin(baseUrl, ownerId) != null

    override suspend fun checkPin(pin: String): Boolean {
        val saved = locks.pin(baseUrl, ownerId) ?: return true
        return pinAttempts.attempt(AccountKey(baseUrl, ownerId)) { PinHasher.matches(pin, saved.salt, saved.hash) } == PinAttempt.Right
    }

    override fun pinLockedFor(): Duration? = pinAttempts.lockedFor(AccountKey(baseUrl, ownerId))

    override suspend fun setPin(pin: String) {
        locks.savePin(baseUrl, ownerId, hashed(pin))
    }

    override suspend fun subAccounts(): List<SubAccount> =
        if (!canManage) emptyList() else locks.subAccounts(baseUrl, ownerId).map { stored -> stored.toSubAccount() }

    override suspend fun addSubAccount(name: String, pin: String, maxAge: Int?, look: SubAccountLook, timed: Boolean): SubAccount {
        val parent = ownerId
        check(locks.pin(baseUrl, parent) != null) { "set a PIN on the owner's account first" }
        require(name.isNotBlank()) { "a sub account needs a name" }
        val now = clock.now().toEpochMilliseconds()
        val stored = StoredSubAccount(
            id = UUID.randomUUID().toString(),
            baseUrl = baseUrl,
            parentUserId = parent,
            name = name.trim(),
            maxAge = maxAge,
            pin = hashed(pin),
            createdAtMillis = now,
            lastUsedAtMillis = now,
            look = look.code(),
            timed = timed,
        )
        locks.insertSubAccount(stored)
        return stored.toSubAccount()
    }

    override suspend fun setMaxAge(id: String, maxAge: Int?) {
        ownedAccount(id)
        locks.setMaxAge(id, maxAge)
    }

    override suspend fun setLook(id: String, look: SubAccountLook) {
        ownedAccount(id)
        locks.setLook(id, look.code())
    }

    override suspend fun setTimed(id: String, timed: Boolean) {
        ownedAccount(id)
        locks.setTimed(id, timed)
    }

    override suspend fun remove(id: String) {
        ownedAccount(id)
        locks.deleteSubAccount(id)
    }

    /** [id], checked to be one of the owner's. */
    private suspend fun ownedAccount(id: String): StoredSubAccount {
        val account = checkNotNull(locks.subAccount(id)) { "no sub account $id" }
        check(account.baseUrl == baseUrl && account.parentUserId == ownerId) { "not this owner's sub account" }
        return account
    }

    private fun hashed(pin: String): StoredPin {
        PinHasher.requireValid(pin)
        val salt = PinHasher.newSalt()
        return StoredPin(hash = PinHasher.hash(pin, salt), salt = salt)
    }
}
