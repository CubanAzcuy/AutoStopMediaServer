package gives.robert.lgtv.trakt.api

import gives.robert.lgtv.storage.api.AccountKey
import kotlinx.coroutines.flow.Flow

/** Where an account's Trakt link stands. */
sealed interface TraktLink {
    /** This build has no Trakt API app (local.properties trakt.clientId / trakt.clientSecret). */
    data object Unavailable : TraktLink

    data object NotLinked : TraktLink

    /** Asking Trakt for a code. */
    data object Starting : TraktLink

    /** Waiting for the user to enter [userCode] at [url] (on their phone). */
    data class Waiting(val userCode: String, val url: String) : TraktLink

    /** Linked to the Trakt user [username]. */
    data class Linked(val username: String) : TraktLink

    /** Linking didn't work: [message] says why. Starting again is allowed. */
    data class Failed(val message: String) : TraktLink
}

/**
 * Linking accounts to Trakt, on this TV. Every account links its own (a sub account's is linked
 * by the owner, from Parental controls). Linking runs in the app's scope: it carries on if the
 * panel that started it closes.
 */
interface TraktAccounts {
    /** [account]'s link, and every change to it. */
    fun link(account: AccountKey): Flow<TraktLink>

    /** Starts linking [account]: [link] turns Starting, then Waiting with the code, then Linked (or Failed). */
    fun startLinking(account: AccountKey)

    /** Stops waiting for the code to be entered; back to how it was. */
    fun cancelLinking(account: AccountKey)

    /** Forgets [account]'s Trakt sign-in on this TV. */
    suspend fun unlink(account: AccountKey)
}
