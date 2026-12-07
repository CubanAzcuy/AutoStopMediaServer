package gives.robert.lgtv.data.account.api

import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.sdk.session.SubAccountLook
import kotlin.time.Duration

/**
 * A sub account under a saved user: its own PIN, titles up to [maxAge] (null: all ages), its
 * [look], and whether it has a time limit ([timed]: a time is picked at each sign-in).
 */
data class SubAccount(
    val id: String,
    val name: String,
    val maxAge: Int?,
    val look: SubAccountLook = SubAccountLook.SIMPLE,
    val timed: Boolean = false,
)

/** A saved user: whether signing in asks for a PIN ([hasPin]), and their sub accounts. */
data class UserAccount(val user: SavedUser, val hasPin: Boolean, val subAccounts: List<SubAccount>)

/** A saved server and its saved users (none: nobody's signed in there yet). */
data class ServerAccounts(val server: SavedServer, val users: List<UserAccount>)

/** How a sign-in went. */
enum class SignInResult {
    SignedIn,

    /** The account has a PIN and none was given: ask for it. */
    PinNeeded,

    WrongPin,

    /** A timed sub account, PIN right: ask how long, then sign in with it. */
    TimeNeeded,
}

/**
 * Every account saved on this TV, and signing in to one: a saved user, or one of their sub
 * accounts. App-wide (before anyone's signed in).
 */
interface AccountRepository {
    /** Every saved server in saved order, its users, and each user's sub accounts. */
    suspend fun accounts(): List<ServerAccounts>

    /**
     * Signs in as [user] on [server], or as their [subAccount], with the saved token (the server
     * isn't asked). A user with a PIN, and every sub account, needs the right [pin]; a timed sub
     * account also needs the time it may watch for ([allowance]).
     */
    suspend fun signIn(server: SavedServer, user: SavedUser, subAccount: SubAccount?, pin: String?, allowance: Duration? = null): SignInResult
}

/**
 * The signed-in owner's PIN and sub accounts: the server and user come from the session, so
 * only what was typed is passed. Only the primary account owner manages these ([canManage]);
 * in a sub account's session every change fails (IllegalStateException).
 */
interface SubAccountRepository {
    val canManage: Boolean

    suspend fun hasPin(): Boolean

    /** Whether [pin] is the owner's (true when they have none). */
    suspend fun checkPin(pin: String): Boolean

    /** Sets or changes the owner's PIN (4 digits). */
    suspend fun setPin(pin: String)

    /** Oldest first. */
    suspend fun subAccounts(): List<SubAccount>

    /** A new sub account with its own [pin], showing titles up to [maxAge] (null: all), with [look], timed or not. The owner needs a PIN first. */
    suspend fun addSubAccount(name: String, pin: String, maxAge: Int?, look: SubAccountLook = SubAccountLook.SIMPLE, timed: Boolean = false): SubAccount

    suspend fun setMaxAge(id: String, maxAge: Int?)

    suspend fun setLook(id: String, look: SubAccountLook)

    /** Turns [id]'s time limit on or off. */
    suspend fun setTimed(id: String, timed: Boolean)

    suspend fun remove(id: String)
}
