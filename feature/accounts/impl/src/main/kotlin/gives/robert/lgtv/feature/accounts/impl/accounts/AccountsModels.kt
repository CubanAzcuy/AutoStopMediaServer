package gives.robert.lgtv.feature.accounts.impl.accounts

import androidx.compose.ui.graphics.Color
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.sdk.api.server.ServerKind
import gives.robert.lgtv.ui.LoadingMessage

/**
 * The accounts list once it's read ([loadingMessage] until then): one row per saved user on a
 * saved server, each followed by its sub accounts, servers with no one saved as a row of their
 * own, then Add server. [pinPrompt]: asking for a PIN before signing in; null otherwise.
 */
data class AccountsState(
    val loadingMessage: LoadingMessage? = null,
    val rows: List<AccountRow> = emptyList(),
    /** OK on a row: sign in (asking for its PIN first, when it has one; with no user, sign someone in to that server). */
    val onAccountClick: (AccountRow) -> Unit = {},
    val onAddServerClick: () -> Unit = {},
    val onBack: () -> Unit = {},
    val pinPrompt: PinPrompt? = null,
    /** A timed sub account, PIN right: how long it may watch. */
    val timePicker: TimePicker? = null,
    /** Why the last session ended ("Time's up"), under the title. */
    val notice: String? = null,
) : UiState

/** Picking how long a timed sub account may watch: [title], the [options], OK on one signs in. */
data class TimePicker(val title: String, val options: List<TimeOption>, val onPick: (TimeOption) -> Unit, val onCancel: () -> Unit)

/** One length of time: [label] ("1 hour") and its [minutes]. */
data class TimeOption(val label: String, val minutes: Int)

/**
 * One row: the server ([kind]'s icon and [serverName]) and, under it, the user ([user]; null when
 * the server has no one saved: the row then signs someone in). A sub account's row has [subAccount].
 * [signedIn]: the account in use. [locked]: signing in asks for a PIN.
 */
data class AccountRow(
    val baseUrl: String,
    val kind: ServerKind,
    val serverName: String,
    val user: AccountUser?,
    val subAccount: SubAccountRow? = null,
    val signedIn: Boolean,
    val locked: Boolean,
)

/** A sub account under the row's user: its name, and its mode and age limit ([ageLabel]: "Timed · Up to age 8"). */
data class SubAccountRow(val id: String, val name: String, val ageLabel: String)

/** A saved user as the row draws them: [fallbackColor] behind their initial when there's no picture. */
data class AccountUser(
    val userId: String,
    val name: String,
    val imageUrl: String?,
    val fallbackColor: Color,
)

/** Asking for a PIN: [title] ("Enter Rob's PIN"), [message] (why the last try failed, if it did). */
data class PinPrompt(
    val title: String,
    val message: String?,
    val onEntered: (String) -> Unit,
    val onCancel: () -> Unit,
)

/** Events carry ids; the presenter looks up the saved server, user and sub account. */
sealed interface AccountsEvent : UiEvent {
    data class AccountClicked(val baseUrl: String, val userId: String?, val subAccountId: String?) : AccountsEvent
    data class PinEntered(val pin: String) : AccountsEvent
    data object PinCancelled : AccountsEvent
    data class TimePicked(val minutes: Int) : AccountsEvent
    data object AddServerClicked : AccountsEvent
    data object BackPressed : AccountsEvent
}
