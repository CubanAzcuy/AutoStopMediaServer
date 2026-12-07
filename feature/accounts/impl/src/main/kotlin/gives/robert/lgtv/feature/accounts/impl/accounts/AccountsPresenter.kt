package gives.robert.lgtv.feature.accounts.impl.accounts

import dev.zacsweers.metro.AppScope
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.data.account.api.AccountRepository
import gives.robert.lgtv.data.account.api.ServerAccounts
import gives.robert.lgtv.data.account.api.SignInResult
import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.feature.main.api.Main
import gives.robert.lgtv.feature.serveradd.api.ServerAdd
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.session.PrimaryAccountOwner
import gives.robert.lgtv.sdk.session.SignInManager
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.storage.api.SavedServer
import gives.robert.lgtv.storage.api.SavedUser
import kotlin.time.Duration
import kotlin.time.Duration.Companion.minutes
import gives.robert.lgtv.ui.avatarColorFor
import gives.robert.lgtv.ui.board.BoardAccent
import gives.robert.lgtv.ui.loading.Destination
import gives.robert.lgtv.ui.loading.LoadingPhrases
import gives.robert.lgtv.ui.message
import gives.robert.lgtv.feature.accounts.impl.parental.ParentalPresenter

/**
 * Every saved account in one list (server, then user, then that user's sub accounts), the one in
 * use marked. Picking one signs it in with the saved token and opens Main; a user with a PIN, and
 * every sub account, asks for its PIN first. A server with no one saved, or Add server, opens the
 * add flow. App scoped: it's shown signed in (from Settings, or Back from Main) and signed out (at start).
 */
@ContributesIntoMap(AppScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(AccountsPresenter::class)
@Inject
class AccountsPresenter(
    private val accounts: AccountRepository,
    private val signInManager: SignInManager,
    private val phrases: LoadingPhrases,
) : StatefulPresenter<AccountsEvent, AccountsState, AccountsPresenter.Internal>(Internal()) {

    /** The saved servers in their saved order, each with its users (tokens stay in here) and their sub accounts. */
    data class Internal(
        val loading: Boolean = true,
        val accounts: List<ServerAccounts> = emptyList(),
        /** Waiting for this account's PIN; null when no PIN is asked for. */
        val asking: Asking? = null,
        /** A timed sub account whose PIN was right ([Asking.pin]), waiting for how long. */
        val choosingTime: Asking? = null,
    )

    /** The account a PIN is being asked for, and [wrong] after a wrong try. */
    data class Asking(val server: SavedServer, val user: SavedUser, val subAccount: SubAccount?, val wrong: Boolean = false, val pin: String? = null)

    companion object {
        /** The times a timed sub account can be given at sign-in. */
        private val TIME_OPTIONS = listOf(15, 30, 45, 60, 90, 105, 120, 180).map { minutes ->
            TimeOption(if (minutes < 60) "$minutes minutes" else if (minutes % 60 == 0) "${minutes / 60} hour${if (minutes > 60) "s" else ""}" else "${minutes / 60} h ${minutes % 60} min", minutes)
        }
    }

    private enum class Work { Load }

    // ── Callbacks: made once, so every state holds the same instances ─────────────────────────────

    private val onAccountClick: (AccountRow) -> Unit = { row ->
        sink(AccountsEvent.AccountClicked(row.baseUrl, row.user?.userId, row.subAccount?.id))
    }
    private val onPinEntered: (String) -> Unit = { pin -> sink(AccountsEvent.PinEntered(pin)) }
    private val onPinCancel: () -> Unit = { sink(AccountsEvent.PinCancelled) }
    private val onTimePick: (TimeOption) -> Unit = { option -> sink(AccountsEvent.TimePicked(option.minutes)) }
    private val onAddServerClick: () -> Unit = { sink(AccountsEvent.AddServerClicked) }
    private val onBack: () -> Unit = { sink(AccountsEvent.BackPressed) }

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    /** Read each time it's shown: coming back from adding a server lists it. */
    override suspend fun PresenterScope<Internal>.onStart() {
        launch(Work.Load) {
            val saved = accounts.accounts()
            updateInternal { copy(loading = false, accounts = saved) }
        }
    }

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: AccountsEvent) {
        when (event) {
            is AccountsEvent.AccountClicked -> accountClicked(event.baseUrl, event.userId, event.subAccountId)
            is AccountsEvent.PinEntered -> pinEntered(event.pin)
            AccountsEvent.PinCancelled -> updateInternal { copy(asking = null, choosingTime = null) }
            is AccountsEvent.TimePicked -> internalState.choosingTime?.let { account -> signIn(account, account.pin, event.minutes.minutes) }
            AccountsEvent.AddServerClicked -> navigator.push(ServerAdd())
            AccountsEvent.BackPressed -> navigator.back()
        }
    }

    // ── Handlers ───────────────────────────────────────────────────────────────────────────────────

    /** Signs in now when no PIN is needed; otherwise asks for it first. */
    private suspend fun PresenterScope<Internal>.accountClicked(baseUrl: String, userId: String?, subAccountId: String?) {
        val saved = internalState.accounts.firstOrNull { server -> server.server.baseUrl == baseUrl } ?: return
        val account = saved.users.firstOrNull { user -> user.user.userId == userId }
        if (account == null) {
            navigator.push(ServerAdd(baseUrl))
            return
        }
        val subAccount = subAccountId?.let { id -> account.subAccounts.firstOrNull { sub -> sub.id == id } }
        signIn(Asking(saved.server, account.user, subAccount), pin = null)
    }

    /** The right PIN signs in; a wrong one says so and asks again. */
    private suspend fun PresenterScope<Internal>.pinEntered(pin: String) {
        val asking = internalState.asking ?: return
        signIn(asking, pin)
    }

    /** Signs in (a fresh session: the last one's caches go) and opens Main, or asks for the PIN or the time. */
    private suspend fun PresenterScope<Internal>.signIn(account: Asking, pin: String?, allowance: Duration? = null) {
        when (accounts.signIn(account.server, account.user, account.subAccount, pin, allowance)) {
            SignInResult.SignedIn -> {
                updateInternal { copy(asking = null, choosingTime = null) }
                navigator.goTo(Main())
            }
            SignInResult.PinNeeded -> updateInternal { copy(asking = account.copy(wrong = false)) }
            SignInResult.WrongPin -> updateInternal { copy(asking = account.copy(wrong = true)) }
            SignInResult.TimeNeeded -> updateInternal { copy(asking = null, choosingTime = account.copy(pin = pin)) }
        }
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState(): AccountsState {
        val current = signInManager.signedIn.value?.active
        return AccountsState(
            loadingMessage = phrases.message(Destination.SelectServer, BoardAccent.Jellyfin).takeIf { loading },
            rows = accounts.flatMap { saved ->
                if (saved.users.isEmpty()) listOf(rowOf(saved.server, user = null, subAccount = null, signedIn = false, locked = false))
                else saved.users.flatMap { account ->
                    val user = account.user
                    val inUse = current?.baseUrl == saved.server.baseUrl && current.user?.id == user.userId
                    val currentSub = (current as? SubAccountSession)?.subAccount?.id
                    listOf(rowOf(saved.server, user, subAccount = null, signedIn = inUse && current is PrimaryAccountOwner, locked = account.hasPin)) +
                        account.subAccounts.map { subAccount ->
                            rowOf(saved.server, user, subAccount, signedIn = inUse && currentSub == subAccount.id, locked = true)
                        }
                }
            },
            onAccountClick = onAccountClick,
            onAddServerClick = onAddServerClick,
            onBack = onBack,
            notice = signInManager.signOutNotice.value,
            timePicker = choosingTime?.let { pending ->
                TimePicker("How long can ${pending.subAccount?.name ?: pending.user.userName} watch?", TIME_OPTIONS, onTimePick, onPinCancel)
            },
            pinPrompt = asking?.let { pending ->
                PinPrompt(
                    title = "Enter ${pending.subAccount?.name ?: pending.user.userName}'s PIN",
                    message = if (pending.wrong) "That PIN isn't right. Try again." else null,
                    onEntered = onPinEntered,
                    onCancel = onPinCancel,
                )
            },
        )
    }

    private fun rowOf(server: SavedServer, user: SavedUser?, subAccount: SubAccount?, signedIn: Boolean, locked: Boolean) = AccountRow(
        baseUrl = server.baseUrl,
        kind = server.kind,
        serverName = server.name,
        user = user?.let {
            AccountUser(userId = it.userId, name = it.userName, imageUrl = it.imageUrl, fallbackColor = avatarColorFor(subAccount?.id ?: it.userId))
        },
        subAccount = subAccount?.let { account -> SubAccountRow(account.id, account.name, ParentalPresenter.summary(account)) },
        signedIn = signedIn,
        locked = locked,
    )
}
