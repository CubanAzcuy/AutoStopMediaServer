package gives.robert.lgtv.feature.accounts.impl.parental

import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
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
import kotlin.time.Duration
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * The signed-in owner's PIN and sub accounts. Each change is a few steps (one sheet at a time);
 * signed in already, so the owner's PIN is only asked for to change it:
 * - Set PIN: type it, type it again. Change PIN: the current one first.
 * - Add sub account (without a PIN of their own, the owner sets one first): a name, its PIN twice, its look, its time limit, then its age limit.
 * - A sub account's line: change its look, its time limit or its age limit, or remove it (asked twice).
 * Sub accounts saved with no owner PIN: the screen starts by asking for one.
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
        /** After too many wrong PINs: how long none is taken. */
        val lockedFor: Duration? = null,
        val notice: String? = null,
        /** The sub account whose Trakt is being linked (its code panel shows). */
        val traktLinking: String? = null,
    )

    /** What came of a typed PIN or a picked option. */
    private sealed interface AnswerResult {
        data class AskNext(val step: Step, val wrong: Boolean = false, val lockedFor: Duration? = null) : AnswerResult

        /** It's saved; [notice] says so ("PIN set"). */
        data class Done(val notice: String) : AnswerResult

        /** The owner's first PIN is saved; the new sub account's [step] follows. */
        data class PinSetThenAsk(val step: Step) : AnswerResult
        data class ChangeTrakt(val subAccountId: String) : AnswerResult

        /** Thought better of it: nothing changes. */
        data object Cancelled : AnswerResult
        data object Ignored : AnswerResult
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
            val pinMissing = !saved.hasPin && saved.subAccounts.isNotEmpty()
            val step = if (pinMissing && progress.step == null) Step.NewPin(PinReason.HAS_SUB_ACCOUNTS) else progress.step
            progress = progress.copy(saved = saved, step = step)
        }
        // Linked: the code panel's done.
        SideEffect(traktLinks, traktLinking) {
            if (traktLinks[traktLinking] is TraktLink.Linked) progress = progress.copy(traktLinking = null)
        }

        val eventSink = rememberEventSink<ParentalEvent> { event ->
            when (event) {
                ParentalEvent.SetPinClicked ->
                    progress = progress.copy(step = if (progress.saved?.hasPin == true) Step.CurrentPin else Step.NewPin(), wrong = false)
                ParentalEvent.AddSubAccountClicked ->
                    progress = progress.copy(step = if (progress.saved?.hasPin == true) Step.SubName("") else Step.NewPin(PinReason.ADDING_SUB_ACCOUNT), wrong = false)
                is ParentalEvent.SubAccountClicked -> progress = progress.copy(step = Step.Change(event.subAccountId), wrong = false)
                is ParentalEvent.NameChanged -> if (progress.step is Step.SubName) progress = progress.copy(step = Step.SubName(event.name))
                ParentalEvent.NameDone -> {
                    val name = (progress.step as? Step.SubName)?.name?.trim().orEmpty()
                    if (name.isNotEmpty()) progress = progress.copy(step = Step.SubPin(name))
                }
                is ParentalEvent.PinEntered, is ParentalEvent.OptionPicked -> scope.launch {
                    val result = when (event) {
                        is ParentalEvent.PinEntered -> answerPin(progress.step, event.pin)
                        is ParentalEvent.OptionPicked -> answerOption(progress.step, event.index)
                        else -> AnswerResult.Ignored
                    }
                    when (result) {
                        is AnswerResult.AskNext -> progress = progress.copy(step = result.step, wrong = result.wrong, lockedFor = result.lockedFor)
                        is AnswerResult.Done -> {
                            val saved = readSaved()
                            progress = progress.copy(saved = saved, step = null, wrong = false, notice = result.notice)
                        }
                        is AnswerResult.PinSetThenAsk -> {
                            val saved = readSaved()
                            progress = progress.copy(saved = saved, step = result.step, wrong = false, lockedFor = null)
                        }
                        // Links the sub account (its code panel shows), or unlinks it.
                        is AnswerResult.ChangeTrakt -> {
                            val account = traktKeyOf(result.subAccountId)
                            progress = progress.copy(step = null, wrong = false)
                            when (traktLinks[result.subAccountId] ?: TraktLink.NotLinked) {
                                TraktLink.NotLinked, is TraktLink.Failed, TraktLink.Starting, is TraktLink.Waiting -> {
                                    progress = progress.copy(notice = null)
                                    trakt.startLinking(account)
                                    progress = progress.copy(traktLinking = result.subAccountId)
                                }
                                is TraktLink.Linked -> {
                                    trakt.unlink(account)
                                    progress = progress.copy(notice = "Trakt unlinked")
                                }
                                TraktLink.Unavailable -> progress = progress.copy(notice = TraktText.rowDetail(TraktLink.Unavailable))
                            }
                        }
                        AnswerResult.Cancelled -> progress = progress.copy(step = null, wrong = false)
                        AnswerResult.Ignored -> Unit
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
                pinPrompt = ParentalText.pinPromptFor(step, progress.wrong, progress.lockedFor),
                newName = (step as? Step.SubName)?.name,
                picker = ParentalText.pickerFor(step, subAccounts, traktLinks),
                notice = progress.notice,
                traktPanel = traktLinking?.let { subAccountId -> TraktText.panel(traktLinks[subAccountId] ?: TraktLink.Starting) },
            ),
            eventSink,
        )
    }

    private suspend fun readSaved() = Saved(accounts.hasPin(), accounts.subAccounts())

    /** Saves once the last step is answered. */
    private suspend fun answerPin(step: Step?, pin: String): AnswerResult = when (step) {
        Step.CurrentPin ->
            if (accounts.checkPin(pin)) AnswerResult.AskNext(Step.NewPin())
            else AnswerResult.AskNext(Step.CurrentPin, wrong = true, lockedFor = accounts.pinLockedFor())
        is Step.NewPin -> AnswerResult.AskNext(Step.ConfirmPin(pin, step.reason))
        is Step.ConfirmPin ->
            if (pin != step.first) AnswerResult.AskNext(Step.NewPin(step.reason), wrong = true)
            else {
                accounts.setPin(pin)
                if (step.reason == PinReason.ADDING_SUB_ACCOUNT) AnswerResult.PinSetThenAsk(Step.SubName(""))
                else AnswerResult.Done("PIN set")
            }
        is Step.SubPin -> AnswerResult.AskNext(Step.SubConfirmPin(step.name, pin))
        is Step.SubConfirmPin ->
            if (pin != step.first) AnswerResult.AskNext(Step.SubPin(step.name), wrong = true)
            else AnswerResult.AskNext(Step.SubLook(step.name, pin))
        else -> AnswerResult.Ignored
    }

    /** Saves once the last step is answered. An index that isn't one of the step's options is ignored. */
    private suspend fun answerOption(step: Step?, index: Int): AnswerResult = when (step) {
        is Step.SubLook -> SubAccountLook.entries.getOrNull(index)
            ?.let { look -> AnswerResult.AskNext(Step.SubTimed(step.name, step.pin, look)) }
            ?: AnswerResult.Ignored
        is Step.SubTimed -> AnswerResult.AskNext(Step.SubAge(step.name, step.pin, step.look, timed = index == 1))
        is Step.SubAge ->
            if (index !in ParentalText.AGES.indices) AnswerResult.Ignored
            else {
                accounts.addSubAccount(step.name, step.pin, ParentalText.AGES[index], step.look, step.timed)
                AnswerResult.Done("${step.name}'s account added: pick it on the Accounts screen")
            }
        is Step.Change -> when (index) {
            0 -> AnswerResult.AskNext(Step.ChangeLook(step.subAccountId))
            1 -> AnswerResult.AskNext(Step.ChangeTimed(step.subAccountId))
            2 -> AnswerResult.AskNext(Step.ChangeAge(step.subAccountId))
            3 -> AnswerResult.ChangeTrakt(step.subAccountId)
            4 -> AnswerResult.AskNext(Step.ConfirmRemove(step.subAccountId))
            else -> AnswerResult.Ignored
        }
        is Step.ChangeLook -> SubAccountLook.entries.getOrNull(index)
            ?.let { look ->
                accounts.setLook(step.subAccountId, look)
                AnswerResult.Done("Look changed")
            }
            ?: AnswerResult.Ignored
        is Step.ChangeTimed -> {
            accounts.setTimed(step.subAccountId, timed = index == 1)
            AnswerResult.Done(if (index == 1) "Time limit on: a time is asked at sign-in" else "Time limit off")
        }
        is Step.ChangeAge ->
            if (index !in ParentalText.AGES.indices) AnswerResult.Ignored
            else {
                accounts.setMaxAge(step.subAccountId, ParentalText.AGES[index])
                AnswerResult.Done("Age limit changed")
            }
        is Step.ConfirmRemove -> when (index) {
            0 -> AnswerResult.Cancelled
            1 -> {
                accounts.remove(step.subAccountId)
                AnswerResult.Done("Account removed")
            }
            else -> AnswerResult.Ignored
        }
        else -> AnswerResult.Ignored
    }

    /** The PIN, each sub account and Add sub account. */
    private fun linesOf(hasPin: Boolean, subAccounts: List<SubAccount>): List<ParentalLine> {
        val pinLine = ParentalLine(
            label = if (hasPin) "Change PIN" else "Set PIN",
            detail = if (hasPin) "Asked before signing in as ${active.displayName}" else "4 digits, asked before signing in as ${active.displayName}. Needed for sub accounts",
            onOk = ParentalEvent.SetPinClicked,
        )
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
