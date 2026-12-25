package gives.robert.lgtv.feature.accounts.impl.parental

import gives.robert.lgtv.data.account.api.SubAccount
import gives.robert.lgtv.feature.accounts.impl.accounts.PinPrompt
import gives.robert.lgtv.feature.main.api.TraktText
import gives.robert.lgtv.sdk.session.SubAccountLook
import gives.robert.lgtv.trakt.api.TraktLink
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds

/** Parental controls' words: each step's question and choices. */
internal object ParentalText {
    private const val OWNER_PIN_FIRST_TITLE = "First, a PIN for your own profile"
    private const val OWNER_PIN_FIRST_HINT = "Without it, anyone could switch from a child's profile to yours."

    /** The ages a sub account can be limited to (it shows titles suitable up to it); null: all. */
    val AGES: List<Int?> = listOf(null) + (2..17)

    private val AgeOptions = AGES.map { age -> PickOption(if (age == null) "All ages" else "Up to $age") }

    private val LookOptions = SubAccountLook.entries.map { look -> PickOption(lookLabel(look), lookDetail(look)) }

    /** The time limit: off, or on (index 1). */
    private val TimedOptions = listOf(
        PickOption("No time limit", "Watch as long as they like"),
        PickOption("Time limit", "A time is picked at each sign-in; only what fits is offered"),
    )

    /** What to change on a sub account's line (Trakt and Remove account follow). */
    private val ChangeOptions = listOf(PickOption("Look"), PickOption("Time limit"), PickOption("Age limit"))

    private val RemoveOption = PickOption("Remove account", "And its favourites, watch progress and Trakt link")

    /** Removing is asked again: keeping it (index 0, focused first), or removing it (index 1). */
    private val ConfirmRemoveOptions = listOf(PickOption("Keep it"), PickOption("Remove it", "This can't be undone"))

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

    /** The choice a [step] asks for; null: it asks for something else. */
    fun pickerFor(step: Step?, subAccounts: List<SubAccount>, traktLinks: Map<String, TraktLink>): OptionPicker? {
        fun account(id: String) = subAccounts.firstOrNull { it.id == id }
        return when (step) {
            is Step.SubLook -> OptionPicker("${step.name}'s look", LookOptions, selected = null)
            is Step.SubTimed -> OptionPicker("A time limit for ${step.name}?", TimedOptions, selected = null)
            is Step.SubAge -> OptionPicker("${step.name}'s age limit", AgeOptions, selected = null)
            is Step.Change -> OptionPicker(
                account(step.subAccountId)?.name ?: "Sub account",
                ChangeOptions + PickOption(TraktText.ROW_LABEL, TraktText.rowDetail(traktLinks[step.subAccountId] ?: TraktLink.NotLinked)) + RemoveOption,
                selected = null,
            )
            is Step.ConfirmRemove -> OptionPicker("Remove ${account(step.subAccountId)?.name ?: "Sub account"}'s account?", ConfirmRemoveOptions, selected = null)
            is Step.ChangeLook -> account(step.subAccountId).let { account ->
                OptionPicker("${account?.name ?: "Sub account"}'s look", LookOptions, selected = account?.look?.ordinal)
            }
            is Step.ChangeTimed -> account(step.subAccountId).let { account ->
                OptionPicker("${account?.name ?: "Sub account"}'s time limit", TimedOptions, selected = account?.let { if (it.timed) 1 else 0 })
            }
            is Step.ChangeAge -> account(step.subAccountId).let { account ->
                OptionPicker("${account?.name ?: "Sub account"}'s age limit", AgeOptions, selected = account?.let { AGES.indexOf(it.maxAge) })
            }
            else -> null
        }
    }

    /** "Too many tries. Wait 30 seconds." ([wait] rounded up; in minutes from one up). */
    fun lockedMessage(wait: Duration): String {
        val seconds = (wait + 999.milliseconds).inWholeSeconds
        val minutes = (seconds + 59) / 60
        val length = when {
            seconds < 60 -> if (seconds == 1L) "1 second" else "$seconds seconds"
            else -> if (minutes == 1L) "1 minute" else "$minutes minutes"
        }
        return "Too many tries. Wait $length."
    }

    /** The PIN a [step] asks for ([wrong]: after a wrong try; [lockedFor]: too many); null: it asks for something else. */
    fun pinPromptFor(step: Step?, wrong: Boolean, lockedFor: Duration? = null): PinPrompt? {
        val title = when (step) {
            Step.CurrentPin -> "Enter your current PIN"
            is Step.NewPin -> if (step.reason == PinReason.OWNER_ASKED) "Choose a 4-digit PIN" else OWNER_PIN_FIRST_TITLE
            is Step.ConfirmPin -> "Enter it again"
            is Step.SubPin -> "Choose ${step.name}'s PIN"
            is Step.SubConfirmPin -> "Enter ${step.name}'s PIN again"
            else -> return null
        }
        val message = when {
            !wrong -> OWNER_PIN_FIRST_HINT.takeIf { step is Step.NewPin && step.reason != PinReason.OWNER_ASKED }
            lockedFor != null -> lockedMessage(lockedFor)
            step is Step.NewPin || step is Step.SubPin -> "The two didn't match. Start again."
            else -> "That PIN isn't right. Try again."
        }
        return PinPrompt(title, message)
    }
}
