package gives.robert.lgtv.feature.accounts.impl.accounts

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.data.account.api.AccountRepository
import gives.robert.lgtv.data.account.api.ParentPinCheck
import gives.robert.lgtv.data.account.api.ServerAccounts
import gives.robert.lgtv.data.account.api.SignInResult
import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.feature.accounts.impl.parental.ParentalText
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.presenter.rememberRetainedScope
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import gives.robert.lgtv.ui.avatarColorFor
import gives.robert.lgtv.ui.board.BoardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.rememberLoadingMessage
import kotlin.time.Duration
import kotlin.time.Duration.Companion.minutes
import kotlinx.coroutines.launch

/**
 * Every saved account in one list (server, then user, then that user's sub accounts), the one in
 * use marked. Picking one signs it in with the saved token and opens Main; a user with a PIN, and
 * every sub account, asks for its PIN first. A server with no one saved, or Add server, opens the
 * add flow. While the TV has child profiles, a user with no PIN and the add flow ask for a
 * parent's PIN first. App scoped: it's shown signed in (from Settings, or Back from Main) and signed out (at start).
 */
@ContributesIntoMap(AppScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(AccountsPresenter::class)
@Inject
class AccountsPresenter(
    private val accounts: AccountRepository,
    private val signInManager: SignInManager,
    private val phrases: LoadingPhrases,
) : Presenter<AccountsEvent, AccountsState> {

    companion object {
        private const val PARENT_PIN_TITLE = "A parent's PIN"
        private const val PARENT_PIN_TO_SIGN_IN = "This profile has no PIN, and this TV has child profiles."
        private const val PARENT_PIN_TO_ADD = "Adding a server needs a parent's PIN on this TV."

        /** The times a timed sub account can be given at sign-in. */
        private val TIME_OPTIONS = listOf(15, 30, 45, 60, 90, 105, 120, 180).map { minutes ->
            TimeOption(if (minutes < 60) "$minutes minutes" else if (minutes % 60 == 0) "${minutes / 60} hour${if (minutes > 60) "s" else ""}" else "${minutes / 60} h ${minutes % 60} min", minutes)
        }
    }

    /** The account being signed in to. */
    private data class Picked(val server: SavedServer, val user: SavedUser, val subAccount: SubAccount?) {
        val name: String get() = subAccount?.name ?: user.userName
    }

    /** What still has to be asked before signing in, or before adding a server. */
    private sealed interface Asking {
        /**
         * [wrong]: the last try was; [lockedFor]: and there were too many, so none is taken for that long.
         * [forParent]: the account has no PIN, so it's a parent's that's asked for.
         */
        data class Pin(val account: Picked, val wrong: Boolean, val lockedFor: Duration? = null, val forParent: Boolean = false) : Asking

        /** Its [pin] was right; how long may it watch? */
        data class Time(val account: Picked, val pin: String?) : Asking

        /** A parent's PIN, before the add flow opens (for the saved server at [baseUrl]; null: a new one). */
        data class AddServer(val baseUrl: String?, val wrong: Boolean, val lockedFor: Duration? = null) : Asking
    }

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<AccountsState, AccountsEvent> {
        // The saved servers in their saved order, each with its users (tokens stay in here) and their sub accounts.
        var saved by rememberRetained { mutableStateOf<List<ServerAccounts>?>(null) }
        var asking by rememberRetained { mutableStateOf<Asking?>(null) }
        val scope = rememberRetainedScope()
        val signedIn by signInManager.signedIn.collectAsStateWithLifecycle()
        val notice by signInManager.signOutNotice.collectAsStateWithLifecycle()

        // Read each time it's shown: coming back from adding a server lists it.
        StartedEffect { saved = accounts.accounts() }

        val eventSink = rememberEventSink<AccountsEvent> { event ->
            when (event) {
                is AccountsEvent.AccountClicked -> saved.orEmpty().firstOrNull { it.server.baseUrl == event.baseUrl }?.let { server ->
                    val account = server.users.firstOrNull { it.user.userId == event.userId }
                    // No one saved on it: sign someone in.
                    if (account == null) scope.launch { asking = addServer(navigator, event.baseUrl) }
                    else scope.launch { asking = signIn(navigator, Picked(server.server, account.user, account.subAccounts.firstOrNull { sub -> sub.id == event.subAccountId })) }
                }
                is AccountsEvent.PinEntered -> when (val now = asking) {
                    is Asking.Pin -> scope.launch { asking = signIn(navigator, now.account, event.pin, forParent = now.forParent) }
                    is Asking.AddServer -> scope.launch { asking = addServer(navigator, now.baseUrl, event.pin) }
                    is Asking.Time, null -> Unit
                }
                is AccountsEvent.TimePicked -> (asking as? Asking.Time)?.let { now -> scope.launch { asking = signIn(navigator, now.account, now.pin, event.minutes.minutes) } }
                AccountsEvent.PinCancelled -> asking = null
                AccountsEvent.AddServerClicked -> scope.launch { asking = addServer(navigator, baseUrl = null) }
                AccountsEvent.BackPressed -> navigator.back()
            }
        }

        val now = asking
        return Screen(
            AccountsState(
                loadingMessage = rememberLoadingMessage(phrases, Destination.SelectServer, BoardAccent.Jellyfin, loading = saved == null),
                rows = remember(saved, signedIn) { rowsOf(saved.orEmpty(), signedIn?.active) },
                notice = notice,
                pinPrompt = pinPromptOf(now),
                timePicker = (now as? Asking.Time)?.let { TimePicker("How long can ${now.account.name} watch?", TIME_OPTIONS) },
            ),
            eventSink,
        )
    }

    /** Signs in (a fresh session: the last one's caches go) and opens Main. Returns what has to be asked first, or null once it's signed in. */
    private suspend fun signIn(navigator: Navigator, account: Picked, pin: String? = null, allowance: Duration? = null, forParent: Boolean = false): Asking? =
        when (val result = accounts.signIn(account.server, account.user, account.subAccount, pin, allowance)) {
            SignInResult.SignedIn -> {
                navigator.goTo(Main())
                null
            }
            SignInResult.PinNeeded -> Asking.Pin(account, wrong = false)
            SignInResult.ParentPinNeeded -> Asking.Pin(account, wrong = false, forParent = true)
            SignInResult.WrongPin -> Asking.Pin(account, wrong = true, forParent = forParent)
            is SignInResult.LockedOut -> Asking.Pin(account, wrong = true, lockedFor = result.wait, forParent = forParent)
            SignInResult.TimeNeeded -> Asking.Time(account, pin)
        }

    /** Opens the add flow, after a parent's PIN when the TV has child profiles. Returns what has to be asked first, or null once it's open. */
    private suspend fun addServer(navigator: Navigator, baseUrl: String?, pin: String? = null): Asking? =
        when (val check = accounts.checkParentPin(pin)) {
            ParentPinCheck.Passed -> {
                navigator.push(ServerAdd(baseUrl))
                null
            }
            ParentPinCheck.Needed -> Asking.AddServer(baseUrl, wrong = false)
            ParentPinCheck.Wrong -> Asking.AddServer(baseUrl, wrong = true)
            is ParentPinCheck.LockedOut -> Asking.AddServer(baseUrl, wrong = true, lockedFor = check.wait)
        }

    /** The PIN sheet for [asking]; null when it isn't a PIN that's asked for. */
    private fun pinPromptOf(asking: Asking?): PinPrompt? = when (asking) {
        is Asking.Pin ->
            if (asking.forParent) PinPrompt(PARENT_PIN_TITLE, messageOf(asking.wrong, asking.lockedFor) ?: PARENT_PIN_TO_SIGN_IN)
            else PinPrompt("Enter ${asking.account.name}'s PIN", messageOf(asking.wrong, asking.lockedFor))
        is Asking.AddServer -> PinPrompt(PARENT_PIN_TITLE, messageOf(asking.wrong, asking.lockedFor) ?: PARENT_PIN_TO_ADD)
        is Asking.Time, null -> null
    }

    /** Why the last try at a PIN failed, if it did. */
    private fun messageOf(wrong: Boolean, lockedFor: Duration?): String? = when {
        lockedFor != null -> ParentalText.lockedMessage(lockedFor)
        wrong -> "That PIN isn't right. Try again."
        else -> null
    }

    /** One row per user, then their sub accounts; [current] (the account in use) is marked. */
    private fun rowsOf(saved: List<ServerAccounts>, current: AccountSession?): List<AccountRow> = saved.flatMap { server ->
        if (server.users.isEmpty()) return@flatMap listOf(rowOf(server.server, user = null, subAccount = null, signedIn = false, locked = false))
        server.users.flatMap { account ->
            val user = account.user
            val inUse = current?.baseUrl == server.server.baseUrl && current.user?.id == user.userId
            val currentSub = (current as? SubAccountSession)?.subAccount?.id
            listOf(rowOf(server.server, user, subAccount = null, signedIn = inUse && current is PrimaryAccountOwner, locked = account.hasPin)) +
                account.subAccounts.map { sub -> rowOf(server.server, user, sub, signedIn = inUse && currentSub == sub.id, locked = true) }
        }
    }

    private fun rowOf(server: SavedServer, user: SavedUser?, subAccount: SubAccount?, signedIn: Boolean, locked: Boolean) = AccountRow(
        baseUrl = server.baseUrl,
        kind = server.kind,
        serverName = server.name,
        user = user?.let {
            AccountUser(userId = it.userId, name = it.userName, imageUrl = it.imageUrl, fallbackColor = avatarColorFor(subAccount?.id ?: it.userId))
        },
        subAccount = subAccount?.let { account -> SubAccountRow(account.id, account.name, ParentalText.summary(account)) },
        signedIn = signedIn,
        locked = locked,
    )
}
