package gives.robert.lgtv.feature.accounts.impl.parental

import gives.robert.lgtv.trakt.api.TraktAccounts
import gives.robert.lgtv.trakt.api.TraktLink
import gives.robert.lgtv.feature.main.api.TraktText
import gives.robert.lgtv.sdk.session.SubAccountSession
import gives.robert.lgtv.storage.api.AccountKey
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import dev.zacsweers.metro.ClassKey
import dev.zacsweers.metro.ContributesIntoMap
import dev.zacsweers.metro.Inject
import dev.zacsweers.metro.binding
import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.data.account.api.SubAccountRepository
import gives.robert.lgtv.presenter.Presenter
import gives.robert.lgtv.presenter.PresenterScope
import gives.robert.lgtv.presenter.StatefulPresenter
import gives.robert.lgtv.sdk.session.AccountSession
import gives.robert.lgtv.sdk.session.SessionScope
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.feature.accounts.impl.accounts.PinPrompt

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
) : StatefulPresenter<ParentalEvent, ParentalState, ParentalPresenter.Internal>(Internal()) {

    companion object {
        /** The ages a sub account can be limited to (it shows titles suitable up to it); null: all. */
        private val AGES: List<Int?> = listOf(null) + (2..17)

        private val AgeOptions = AGES.map { age -> PickOption(if (age == null) "All ages" else "Up to $age") }

        private val LookOptions = SubAccountLook.entries.map { look -> PickOption(lookLabel(look), lookDetail(look)) }

        /** The time limit: off, or on (index 1). */
        private val TimedOptions = listOf(
            PickOption("No time limit", "Watch as long as they like"),
            PickOption("Time limit", "A time is picked at each sign-in; only what fits is offered"),
        )

        /** What to change on a sub account's line. */
        private val ChangeOptions = listOf(PickOption("Look"), PickOption("Time limit"), PickOption("Age limit"))

        fun ageLabel(maxAge: Int?): String = if (maxAge == null) "All ages" else "Up to age $maxAge"

        fun lookLabel(look: SubAccountLook): String = when (look) {
            SubAccountLook.FULL -> "Full app"
            SubAccountLook.SIMPLE -> "Simple"
            SubAccountLook.GRID -> "Poster grid"
        }

        /** "Poster grid · Timed · Up to age 8". */
        fun summary(account: SubAccount): String =
            listOfNotNull(lookLabel(account.look), "Timed".takeIf { account.timed }, ageLabel(account.maxAge)).joinToString(" · ")

        private fun lookDetail(look: SubAccountLook): String = when (look) {
            SubAccountLook.FULL -> "The whole app, with its age limit"
            SubAccountLook.SIMPLE -> "Its own Home with rows, and a page for each title"
            SubAccountLook.GRID -> "A grid of posters: OK plays it; search lists episodes"
        }
    }

    data class Internal(
        val loading: Boolean = true,
        val hasPin: Boolean = false,
        val subAccounts: List<SubAccount> = emptyList(),
        val step: Step? = null,
        /** A wrong PIN was typed at this step (or the two didn't match). */
        val wrong: Boolean = false,
        val notice: String? = null,
        /** Each sub account's Trakt link, by its id. */
        val traktLinks: Map<String, TraktLink> = emptyMap(),
        /** The sub account whose Trakt is being linked (its code panel shows); null: none. */
        val traktLinking: String? = null,
    )

    /** Where a change is up to. */
    sealed interface Step {
        data object CurrentPin : Step
        data object NewPin : Step
        data class ConfirmPin(val first: String) : Step

        data class SubName(val name: String) : Step
        data class SubPin(val name: String) : Step
        data class SubConfirmPin(val name: String, val first: String) : Step
        data class SubLook(val name: String, val pin: String) : Step
        data class SubTimed(val name: String, val pin: String, val look: SubAccountLook) : Step
        data class SubAge(val name: String, val pin: String, val look: SubAccountLook, val timed: Boolean) : Step

        /** A sub account's line: Look, Time limit or Age limit. */
        data class Change(val subAccountId: String) : Step
        data class ChangeLook(val subAccountId: String) : Step
        data class ChangeTimed(val subAccountId: String) : Step
        data class ChangeAge(val subAccountId: String) : Step
    }

    private enum class Work { Trakt }

    private val userName = active.displayName

    // ── Callbacks ──────────────────────────────────────────────────────────────────────────────────

    private val onSetPin: () -> Unit = { sink(ParentalEvent.SetPinClicked) }
    private val onAddSubAccount: () -> Unit = { sink(ParentalEvent.AddSubAccountClicked) }
    private val onPinEntered: (String) -> Unit = { pin -> sink(ParentalEvent.PinEntered(pin)) }
    private val onNameChange: (String) -> Unit = { name -> sink(ParentalEvent.NameChanged(name)) }
    private val onNameDone: () -> Unit = { sink(ParentalEvent.NameDone) }
    private val onOptionPick: (Int) -> Unit = { index -> sink(ParentalEvent.OptionPicked(index)) }
    private val onCancel: () -> Unit = { sink(ParentalEvent.Cancelled) }
    private val onBack: () -> Unit = { sink(ParentalEvent.BackPressed) }
    private val onTraktCancel: () -> Unit = { sink(ParentalEvent.TraktPanelAnswered(retry = false)) }
    private val onTraktRetry: () -> Unit = { sink(ParentalEvent.TraktPanelAnswered(retry = true)) }

    /** One callback per sub account, made once per account (by id). */
    private val subAccountCallbacks = mutableMapOf<String, () -> Unit>()

    // ── Start ──────────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onStart() {
        reload()
    }

    private suspend fun PresenterScope<Internal>.reload() {
        val hasPin = accounts.hasPin()
        val subAccounts = accounts.subAccounts()
        updateInternal { copy(loading = false, hasPin = hasPin, subAccounts = subAccounts) }
        launch(Work.Trakt) {
            val links = subAccounts.map { account -> trakt.link(traktKeyOf(account.id)).map { link -> account.id to link } }
            if (links.isEmpty()) return@launch
            combine(links) { pairs -> pairs.toMap() }.collect { byAccount ->
                // Linked: the code panel's done.
                updateInternal { copy(traktLinks = byAccount, traktLinking = traktLinking?.takeIf { id -> byAccount[id] !is TraktLink.Linked }) }
            }
        }
    }

    /** A sub account's key, for its Trakt link. */
    private fun traktKeyOf(subAccountId: String) = AccountKey(active.baseUrl, SubAccountSession.accountIdOf(subAccountId))

    // ── Events in ──────────────────────────────────────────────────────────────────────────────────

    override suspend fun PresenterScope<Internal>.onEvent(event: ParentalEvent) {
        when (event) {
            ParentalEvent.SetPinClicked -> go(if (internalState.hasPin) Step.CurrentPin else Step.NewPin)
            ParentalEvent.AddSubAccountClicked -> go(Step.SubName(""))
            is ParentalEvent.SubAccountClicked -> go(Step.Change(event.subAccountId))
            is ParentalEvent.PinEntered -> pinEntered(event.pin)
            is ParentalEvent.NameChanged -> (internalState.step as? Step.SubName)?.let { go(it.copy(name = event.name)) }
            ParentalEvent.NameDone -> (internalState.step as? Step.SubName)?.takeIf { it.name.isNotBlank() }?.let { go(Step.SubPin(it.name.trim())) }
            is ParentalEvent.OptionPicked -> optionPicked(event.index)
            ParentalEvent.Cancelled -> go(null)
            ParentalEvent.BackPressed -> navigator.back()
            is ParentalEvent.TraktPanelAnswered -> internalState.traktLinking?.let { subAccountId ->
                if (event.retry) trakt.startLinking(traktKeyOf(subAccountId))
                else {
                    trakt.cancelLinking(traktKeyOf(subAccountId))
                    updateInternal { copy(traktLinking = null) }
                }
            }
        }
    }

    private suspend fun PresenterScope<Internal>.go(step: Step?, notice: String? = null, wrong: Boolean = false) {
        updateInternal { copy(step = step, wrong = wrong, notice = notice ?: this.notice.takeIf { step != null }) }
    }

    private suspend fun PresenterScope<Internal>.pinEntered(pin: String) {
        when (val step = internalState.step) {
            Step.CurrentPin -> if (accounts.checkPin(pin)) go(Step.NewPin) else go(Step.CurrentPin, wrong = true)
            Step.NewPin -> go(Step.ConfirmPin(pin))
            is Step.ConfirmPin -> {
                if (pin != step.first) return go(Step.NewPin, wrong = true)
                accounts.setPin(pin)
                reload()
                go(null, notice = "PIN set")
            }
            is Step.SubPin -> go(Step.SubConfirmPin(step.name, pin))
            is Step.SubConfirmPin -> if (pin != step.first) go(Step.SubPin(step.name), wrong = true) else go(Step.SubLook(step.name, pin))
            else -> Unit
        }
    }

    private suspend fun PresenterScope<Internal>.optionPicked(index: Int) {
        when (val step = internalState.step) {
            is Step.SubLook -> go(Step.SubTimed(step.name, step.pin, SubAccountLook.entries[index]))
            is Step.SubTimed -> go(Step.SubAge(step.name, step.pin, step.look, timed = index == 1))
            is Step.SubAge -> {
                accounts.addSubAccount(step.name, step.pin, AGES[index], step.look, step.timed)
                reload()
                go(null, notice = "${step.name}'s account added: pick it on the Accounts screen")
            }
            is Step.Change -> when (index) {
                0 -> go(Step.ChangeLook(step.subAccountId))
                1 -> go(Step.ChangeTimed(step.subAccountId))
                2 -> go(Step.ChangeAge(step.subAccountId))
                else -> traktPicked(step.subAccountId)
            }
            is Step.ChangeLook -> {
                accounts.setLook(step.subAccountId, SubAccountLook.entries[index])
                reload()
                go(null, notice = "Look changed")
            }
            is Step.ChangeTimed -> {
                accounts.setTimed(step.subAccountId, timed = index == 1)
                reload()
                go(null, notice = if (index == 1) "Time limit on: a time is asked at sign-in" else "Time limit off")
            }
            is Step.ChangeAge -> {
                accounts.setMaxAge(step.subAccountId, AGES[index])
                reload()
                go(null, notice = "Age limit changed")
            }
            else -> Unit
        }
    }

    /** Change → Trakt: links the sub account (its code panel shows), or unlinks it. */
    private suspend fun PresenterScope<Internal>.traktPicked(subAccountId: String) {
        val key = traktKeyOf(subAccountId)
        when (internalState.traktLinks[subAccountId] ?: TraktLink.NotLinked) {
            TraktLink.NotLinked, is TraktLink.Failed, TraktLink.Starting, is TraktLink.Waiting -> {
                trakt.startLinking(key)
                updateInternal { copy(traktLinking = subAccountId) }
                go(null)
            }
            is TraktLink.Linked -> {
                trakt.unlink(key)
                go(null, notice = "Trakt unlinked")
            }
            TraktLink.Unavailable -> go(null, notice = TraktText.rowDetail(TraktLink.Unavailable))
        }
    }

    // ── Internal state out ─────────────────────────────────────────────────────────────────────────

    override fun Internal.toUiState(): ParentalState {
        val pinLine = ParentalLine(
            label = if (hasPin) "Change PIN" else "Set PIN",
            detail = if (hasPin) "Asked before signing in as $userName" else "4 digits, asked before signing in as $userName. Needed for sub accounts",
            onClick = onSetPin,
        )
        val subAccountLines = if (!hasPin) emptyList() else subAccounts.map { account ->
            ParentalLine(
                label = account.name,
                detail = "${summary(account)} · OK to change",
                onClick = subAccountCallbacks.getOrPut(account.id) { { sink(ParentalEvent.SubAccountClicked(account.id)) } },
            )
        } + ParentalLine("Add sub account", "Its own PIN, a look, a time limit if you like, and an age limit", onAddSubAccount)
        return ParentalState(
            loading = loading,
            userName = userName,
            lines = listOf(pinLine) + subAccountLines,
            pinPrompt = pinPromptFor(step, wrong),
            nameEntry = (step as? Step.SubName)?.let { NameEntry(it.name, onNameChange, onNameDone, onCancel) },
            picker = pickerFor(step),
            notice = notice,
            traktPanel = traktLinking?.let { subAccountId ->
                TraktText.panel(traktLinks[subAccountId] ?: TraktLink.Starting, onCancel = onTraktCancel, onRetry = onTraktRetry)
            },
            onBack = onBack,
        )
    }

    private fun Internal.pickerFor(step: Step?): OptionPicker? {
        fun account(id: String) = subAccounts.firstOrNull { it.id == id }
        return when (step) {
            is Step.SubLook -> OptionPicker("${step.name}'s look", LookOptions, selected = null, onPick = onOptionPick, onCancel = onCancel)
            is Step.SubTimed -> OptionPicker("A time limit for ${step.name}?", TimedOptions, selected = null, onPick = onOptionPick, onCancel = onCancel)
            is Step.SubAge -> OptionPicker("${step.name}'s age limit", AgeOptions, selected = null, onPick = onOptionPick, onCancel = onCancel)
            is Step.Change -> OptionPicker(
                account(step.subAccountId)?.name ?: "Sub account",
                ChangeOptions + PickOption(TraktText.ROW_LABEL, TraktText.rowDetail(traktLinks[step.subAccountId] ?: TraktLink.NotLinked)),
                selected = null,
                onPick = onOptionPick,
                onCancel = onCancel,
            )
            is Step.ChangeLook -> account(step.subAccountId).let { account ->
                OptionPicker("${account?.name ?: "Sub account"}'s look", LookOptions, selected = account?.look?.ordinal, onPick = onOptionPick, onCancel = onCancel)
            }
            is Step.ChangeTimed -> account(step.subAccountId).let { account ->
                OptionPicker("${account?.name ?: "Sub account"}'s time limit", TimedOptions, selected = account?.let { if (it.timed) 1 else 0 }, onPick = onOptionPick, onCancel = onCancel)
            }
            is Step.ChangeAge -> account(step.subAccountId).let { account ->
                OptionPicker("${account?.name ?: "Sub account"}'s age limit", AgeOptions, selected = account?.let { AGES.indexOf(it.maxAge) }, onPick = onOptionPick, onCancel = onCancel)
            }
            else -> null
        }
    }

    private fun pinPromptFor(step: Step?, wrong: Boolean): PinPrompt? {
        val title = when (step) {
            Step.CurrentPin -> "Enter your current PIN"
            Step.NewPin -> "Choose a 4-digit PIN"
            is Step.ConfirmPin -> "Enter it again"
            is Step.SubPin -> "Choose ${step.name}'s PIN"
            is Step.SubConfirmPin -> "Enter ${step.name}'s PIN again"
            else -> return null
        }
        val message = when {
            !wrong -> null
            step is Step.NewPin || step is Step.SubPin -> "The two didn't match. Start again."
            else -> "That PIN isn't right. Try again."
        }
        return PinPrompt(title, message, onPinEntered, onCancel)
    }
}
