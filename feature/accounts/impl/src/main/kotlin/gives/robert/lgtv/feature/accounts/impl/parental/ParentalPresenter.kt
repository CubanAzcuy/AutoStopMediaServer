package gives.robert.lgtv.feature.accounts.impl.parental

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation3.runtime.NavKey
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.data.account.api.SubAccountRepository
import gives.robert.lgtv.feature.main.api.TraktText
import gives.robert.lgtv.navigation.Navigator
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.Screen
import gives.robert.lgtv.presenter.StartedEffect
import gives.robert.lgtv.presenter.rememberEventSink
import gives.robert.lgtv.presenter.rememberRetained
import gives.robert.lgtv.presenter.rememberRetainedScope
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.sdk.session.look
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.trakt.api.TraktAccounts
import gives.robert.lgtv.trakt.api.TraktLink
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * The signed-in owner's PIN and sub accounts. Each change is a few steps (one sheet at a time);
 * signed in already, so the owner's PIN is only asked for to change it:
 * - Set PIN: type it, type it again. Change PIN: the current one first.
 * - Add sub account (needs a PIN): a name, its PIN twice, its look, its time limit, then its age limit.
 * - A sub account's line: change its look, its time limit or its age limit.
 * A forgotten PIN: remove the server and add it again (that clears its PINs and sub accounts).
 */
@ContributesIntoMap(SessionScope::class, binding = binding<Presenter<*, *>>())
@ClassKey(ParentalPresenter::class)
@Inject
class ParentalPresenter(
    private val active: AccountSession,
    private val accounts: SubAccountRepository,
    /** Each sub account's Trakt link (linked from here: a sub account has no settings of its own). */
    private val trakt: TraktAccounts,
) : Presenter<ParentalEvent, ParentalState> {

    /** What's saved: whether there's a PIN, and the sub accounts. */
    private data class Saved(val hasPin: Boolean, val subAccounts: List<SubAccount>)

    /** The [step] asked for now, [wrong] after a wrong PIN (or two that didn't match). */
    private data class Asking(val step: Step, val wrong: Boolean = false)

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<ParentalState, ParentalEvent> {
        var saved by rememberRetained { mutableStateOf<Saved?>(null) }
        var asking by rememberRetained { mutableStateOf<Asking?>(null) }
        var notice by rememberRetained { mutableStateOf<String?>(null) }
        // The sub account whose Trakt is being linked (its code panel shows).
        var traktLinking by rememberRetained { mutableStateOf<String?>(null) }
        val scope = rememberRetainedScope()
        val subAccounts = saved?.subAccounts.orEmpty()
        val traktLinks by remember(subAccounts) { traktLinksOf(subAccounts) }.collectAsStateWithLifecycle(emptyMap())

        suspend fun reload() {
            saved = Saved(accounts.hasPin(), accounts.subAccounts())
        }

        fun ask(step: Step, wrong: Boolean = false) {
            asking = Asking(step, wrong)
        }

        /** Saves [change], then shows it with [done] ("PIN set"). */
        suspend fun save(done: String, change: suspend () -> Unit) {
            change()
            reload()
            asking = null
            notice = done
        }

        StartedEffect { reload() }
        // Linked: the code panel's done.
        LaunchedEffect(traktLinks, traktLinking) { if (traktLinks[traktLinking] is TraktLink.Linked) traktLinking = null }

        suspend fun pinEntered(pin: String) {
            when (val step = asking?.step) {
                Step.CurrentPin -> if (accounts.checkPin(pin)) ask(Step.NewPin) else ask(Step.CurrentPin, wrong = true)
                Step.NewPin -> ask(Step.ConfirmPin(pin))
                is Step.ConfirmPin -> if (pin != step.first) ask(Step.NewPin, wrong = true) else save("PIN set") { accounts.setPin(pin) }
                is Step.SubPin -> ask(Step.SubConfirmPin(step.name, pin))
                is Step.SubConfirmPin -> if (pin != step.first) ask(Step.SubPin(step.name), wrong = true) else ask(Step.SubLook(step.name, pin))
                else -> Unit
            }
        }

        /** Change → Trakt: links the sub account (its code panel shows), or unlinks it. */
        suspend fun traktPicked(subAccountId: String) {
            val account = traktKeyOf(subAccountId)
            asking = null
            when (traktLinks[subAccountId] ?: TraktLink.NotLinked) {
                TraktLink.NotLinked, is TraktLink.Failed, TraktLink.Starting, is TraktLink.Waiting -> {
                    notice = null
                    trakt.startLinking(account)
                    traktLinking = subAccountId
                }
                is TraktLink.Linked -> {
                    trakt.unlink(account)
                    notice = "Trakt unlinked"
                }
                TraktLink.Unavailable -> notice = TraktText.rowDetail(TraktLink.Unavailable)
            }
        }

        suspend fun optionPicked(index: Int) {
            when (val step = asking?.step) {
                is Step.SubLook -> ask(Step.SubTimed(step.name, step.pin, SubAccountLook.entries[index]))
                is Step.SubTimed -> ask(Step.SubAge(step.name, step.pin, step.look, timed = index == 1))
                is Step.SubAge -> save("${step.name}'s account added: pick it on the Accounts screen") {
                    accounts.addSubAccount(step.name, step.pin, ParentalText.AGES[index], step.look, step.timed)
                }
                is Step.Change -> when (index) {
                    0 -> ask(Step.ChangeLook(step.subAccountId))
                    1 -> ask(Step.ChangeTimed(step.subAccountId))
                    2 -> ask(Step.ChangeAge(step.subAccountId))
                    else -> traktPicked(step.subAccountId)
                }
                is Step.ChangeLook -> save("Look changed") { accounts.setLook(step.subAccountId, SubAccountLook.entries[index]) }
                is Step.ChangeTimed -> save(if (index == 1) "Time limit on: a time is asked at sign-in" else "Time limit off") {
                    accounts.setTimed(step.subAccountId, timed = index == 1)
                }
                is Step.ChangeAge -> save("Age limit changed") { accounts.setMaxAge(step.subAccountId, ParentalText.AGES[index]) }
                else -> Unit
            }
        }

        val eventSink = rememberEventSink<ParentalEvent> { event ->
            when (event) {
                ParentalEvent.SetPinClicked -> ask(if (saved?.hasPin == true) Step.CurrentPin else Step.NewPin)
                ParentalEvent.AddSubAccountClicked -> ask(Step.SubName(""))
                is ParentalEvent.SubAccountClicked -> ask(Step.Change(event.subAccountId))
                is ParentalEvent.PinEntered -> scope.launch { pinEntered(event.pin) }
                is ParentalEvent.NameChanged -> if (asking?.step is Step.SubName) ask(Step.SubName(event.name))
                ParentalEvent.NameDone -> (asking?.step as? Step.SubName)?.name?.trim()?.let { name -> if (name.isNotEmpty()) ask(Step.SubPin(name)) }
                is ParentalEvent.OptionPicked -> scope.launch { optionPicked(event.index) }
                ParentalEvent.Cancelled -> {
                    asking = null
                    notice = null
                }
                ParentalEvent.BackPressed -> navigator.back()
                is ParentalEvent.TraktPanelAnswered -> traktLinking?.let { subAccountId ->
                    if (event.retry) trakt.startLinking(traktKeyOf(subAccountId))
                    else {
                        trakt.cancelLinking(traktKeyOf(subAccountId))
                        traktLinking = null
                    }
                }
            }
        }

        val step = asking?.step
        return Screen(
            ParentalState(
                loading = saved == null,
                userName = active.displayName,
                lines = linesOf(saved?.hasPin == true, subAccounts),
                pinPrompt = ParentalText.pinPromptFor(step, asking?.wrong == true),
                newName = (step as? Step.SubName)?.name,
                picker = ParentalText.pickerFor(step, subAccounts, traktLinks),
                notice = notice,
                traktPanel = traktLinking?.let { subAccountId -> TraktText.panel(traktLinks[subAccountId] ?: TraktLink.Starting) },
            ),
            eventSink,
        )
    }

    /** The PIN; then, once there is one, each sub account and Add sub account. */
    private fun linesOf(hasPin: Boolean, subAccounts: List<SubAccount>): List<ParentalLine> {
        val pinLine = ParentalLine(
            label = if (hasPin) "Change PIN" else "Set PIN",
            detail = if (hasPin) "Asked before signing in as ${active.displayName}" else "4 digits, asked before signing in as ${active.displayName}. Needed for sub accounts",
            onOk = ParentalEvent.SetPinClicked,
        )
        if (!hasPin) return listOf(pinLine)
        return listOf(pinLine) +
            subAccounts.map { account -> ParentalLine(account.name, "${ParentalText.summary(account)} · OK to change", ParentalEvent.SubAccountClicked(account.id)) } +
            ParentalLine("Add sub account", "Its own PIN, a look, a time limit if you like, and an age limit", ParentalEvent.AddSubAccountClicked)
    }

    /** Each sub account's Trakt link, by its id. */
    private fun traktLinksOf(subAccounts: List<SubAccount>): Flow<Map<String, TraktLink>> =
        if (subAccounts.isEmpty()) flowOf(emptyMap())
        else combine(subAccounts.map { account -> trakt.link(traktKeyOf(account.id)).map { link -> account.id to link } }) { pairs -> pairs.toMap() }

    /** A sub account's key, for its Trakt link. */
    private fun traktKeyOf(subAccountId: String) = AccountKey(active.baseUrl, SubAccountSession.accountIdOf(subAccountId))
}
