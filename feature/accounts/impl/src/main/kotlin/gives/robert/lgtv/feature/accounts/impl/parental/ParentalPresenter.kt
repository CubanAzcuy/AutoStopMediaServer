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

    /** Everything the screen keeps; each change is a copy of it. */
    private data class Progress(
        val saved: Saved? = null,
        /** What's asked for now. */
        val step: Step? = null,
        /** After a wrong PIN, or two that didn't match. */
        val wrong: Boolean = false,
        val notice: String? = null,
        /** The sub account whose Trakt is being linked (its code panel shows). */
        val traktLinking: String? = null,
    )

    /** Where an answer leads. */
    private sealed interface Next {
        data class Ask(val step: Step, val wrong: Boolean = false) : Next

        /** Makes [change], then says [done] ("PIN set"). */
        data class Save(val done: String, val change: suspend () -> Unit) : Next
        data class Trakt(val subAccountId: String) : Next
        data object Stay : Next
    }

    @Composable
    override fun present(key: NavKey?, navigator: Navigator): Screen<ParentalState, ParentalEvent> {
        var progress by rememberRetained { mutableStateOf(Progress()) }
        val scope = rememberRetainedScope()
        val subAccounts = progress.saved?.subAccounts.orEmpty()
        val traktLinks by remember(subAccounts) { traktLinksOf(subAccounts) }.collectAsStateWithLifecycle(emptyMap())
        val traktLinking = progress.traktLinking

        StartedEffect {
            val saved = readSaved()
            progress = progress.copy(saved = saved)
        }
        // Linked: the code panel's done.
        LaunchedEffect(traktLinks, traktLinking) {
            if (traktLinks[traktLinking] is TraktLink.Linked) progress = progress.copy(traktLinking = null)
        }

        val eventSink = rememberEventSink<ParentalEvent> { event ->
            when (event) {
                ParentalEvent.SetPinClicked ->
                    progress = progress.copy(step = if (progress.saved?.hasPin == true) Step.CurrentPin else Step.NewPin, wrong = false)
                ParentalEvent.AddSubAccountClicked -> progress = progress.copy(step = Step.SubName(""), wrong = false)
                is ParentalEvent.SubAccountClicked -> progress = progress.copy(step = Step.Change(event.subAccountId), wrong = false)
                is ParentalEvent.NameChanged -> if (progress.step is Step.SubName) progress = progress.copy(step = Step.SubName(event.name))
                ParentalEvent.NameDone -> {
                    val name = (progress.step as? Step.SubName)?.name?.trim().orEmpty()
                    if (name.isNotEmpty()) progress = progress.copy(step = Step.SubPin(name))
                }
                is ParentalEvent.PinEntered, is ParentalEvent.OptionPicked -> scope.launch {
                    val next = when (event) {
                        is ParentalEvent.PinEntered -> afterPin(progress.step, event.pin)
                        is ParentalEvent.OptionPicked -> afterOption(progress.step, event.index)
                        else -> Next.Stay
                    }
                    when (next) {
                        is Next.Ask -> progress = progress.copy(step = next.step, wrong = next.wrong)
                        is Next.Save -> {
                            next.change()
                            val saved = readSaved()
                            progress = progress.copy(saved = saved, step = null, wrong = false, notice = next.done)
                        }
                        // Links the sub account (its code panel shows), or unlinks it.
                        is Next.Trakt -> {
                            val account = traktKeyOf(next.subAccountId)
                            progress = progress.copy(step = null, wrong = false)
                            when (traktLinks[next.subAccountId] ?: TraktLink.NotLinked) {
                                TraktLink.NotLinked, is TraktLink.Failed, TraktLink.Starting, is TraktLink.Waiting -> {
                                    progress = progress.copy(notice = null)
                                    trakt.startLinking(account)
                                    progress = progress.copy(traktLinking = next.subAccountId)
                                }
                                is TraktLink.Linked -> {
                                    trakt.unlink(account)
                                    progress = progress.copy(notice = "Trakt unlinked")
                                }
                                TraktLink.Unavailable -> progress = progress.copy(notice = TraktText.rowDetail(TraktLink.Unavailable))
                            }
                        }
                        Next.Stay -> Unit
                    }
                }
                ParentalEvent.Cancelled -> progress = progress.copy(step = null, wrong = false, notice = null)
                ParentalEvent.BackPressed -> navigator.back()
                is ParentalEvent.TraktPanelAnswered -> progress.traktLinking?.let { subAccountId ->
                    if (event.retry) trakt.startLinking(traktKeyOf(subAccountId))
                    else {
                        trakt.cancelLinking(traktKeyOf(subAccountId))
                        progress = progress.copy(traktLinking = null)
                    }
                }
            }
        }

        val step = progress.step
        val hasPin = progress.saved?.hasPin == true
        return Screen(
            ParentalState(
                loading = progress.saved == null,
                userName = active.displayName,
                lines = linesOf(hasPin, subAccounts),
                pinPrompt = ParentalText.pinPromptFor(step, progress.wrong),
                newName = (step as? Step.SubName)?.name,
                picker = ParentalText.pickerFor(step, subAccounts, traktLinks),
                notice = progress.notice,
                traktPanel = traktLinking?.let { subAccountId -> TraktText.panel(traktLinks[subAccountId] ?: TraktLink.Starting) },
            ),
            eventSink,
        )
    }

    private suspend fun readSaved() = Saved(accounts.hasPin(), accounts.subAccounts())

    private suspend fun afterPin(step: Step?, pin: String): Next = when (step) {
        Step.CurrentPin -> if (accounts.checkPin(pin)) Next.Ask(Step.NewPin) else Next.Ask(Step.CurrentPin, wrong = true)
        Step.NewPin -> Next.Ask(Step.ConfirmPin(pin))
        is Step.ConfirmPin -> if (pin != step.first) Next.Ask(Step.NewPin, wrong = true) else Next.Save("PIN set") { accounts.setPin(pin) }
        is Step.SubPin -> Next.Ask(Step.SubConfirmPin(step.name, pin))
        is Step.SubConfirmPin -> if (pin != step.first) Next.Ask(Step.SubPin(step.name), wrong = true) else Next.Ask(Step.SubLook(step.name, pin))
        else -> Next.Stay
    }

    private fun afterOption(step: Step?, index: Int): Next = when (step) {
        is Step.SubLook -> Next.Ask(Step.SubTimed(step.name, step.pin, SubAccountLook.entries[index]))
        is Step.SubTimed -> Next.Ask(Step.SubAge(step.name, step.pin, step.look, timed = index == 1))
        is Step.SubAge -> Next.Save("${step.name}'s account added: pick it on the Accounts screen") {
            accounts.addSubAccount(step.name, step.pin, ParentalText.AGES[index], step.look, step.timed)
        }
        is Step.Change -> when (index) {
            0 -> Next.Ask(Step.ChangeLook(step.subAccountId))
            1 -> Next.Ask(Step.ChangeTimed(step.subAccountId))
            2 -> Next.Ask(Step.ChangeAge(step.subAccountId))
            else -> Next.Trakt(step.subAccountId)
        }
        is Step.ChangeLook -> Next.Save("Look changed") { accounts.setLook(step.subAccountId, SubAccountLook.entries[index]) }
        is Step.ChangeTimed -> Next.Save(if (index == 1) "Time limit on: a time is asked at sign-in" else "Time limit off") {
            accounts.setTimed(step.subAccountId, timed = index == 1)
        }
        is Step.ChangeAge -> Next.Save("Age limit changed") { accounts.setMaxAge(step.subAccountId, ParentalText.AGES[index]) }
        else -> Next.Stay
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
