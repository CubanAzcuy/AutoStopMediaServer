package gives.robert.lgtv.feature.accounts.api

import androidx.navigation3.runtime.NavKey
import kotlinx.serialization.Serializable

/**
 * Every saved account in one list: each row a server (its type and name) and a user on it.
 * Picking one signs that user in and opens Main; the last row adds a server.
 */
@Serializable
data object Accounts : NavKey

/** The signed-in user's PIN and sub accounts: set or change the PIN, add a sub account, change one's age. */
@Serializable
data object ParentalControls : NavKey
