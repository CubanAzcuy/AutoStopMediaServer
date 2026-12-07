package gives.robert.lgtv.feature.accounts.impl.parental

import gives.robert.lgtv.feature.main.api.TraktText
import gives.robert.lgtv.presenter.UiEvent
import gives.robert.lgtv.presenter.UiState
import gives.robert.lgtv.feature.accounts.impl.accounts.PinPrompt

/**
 * Parental controls: [lines] (the PIN, each sub account, Add sub account), and whichever step of a
 * change is showing: a PIN to type ([pinPrompt]), a name ([nameEntry]) or a choice ([picker]:
 * a mode, an age limit, or what to change). [notice]: what just happened ("PIN set").
 */
data class ParentalState(
    val loading: Boolean = true,
    val userName: String = "",
    val lines: List<ParentalLine> = emptyList(),
    val pinPrompt: PinPrompt? = null,
    val nameEntry: NameEntry? = null,
    val picker: OptionPicker? = null,
    val notice: String? = null,
    /** Linking a sub account's Trakt: the code to enter on a phone. Null: not linking. */
    val traktPanel: TraktText.Panel? = null,
    val onBack: () -> Unit = {},
) : UiState

/** One line: [label], a second line, and what OK does. */
data class ParentalLine(val label: String, val detail: String?, val onClick: () -> Unit)

/** Naming a new sub account. */
data class NameEntry(val name: String, val onNameChange: (String) -> Unit, val onNext: () -> Unit, val onCancel: () -> Unit)

/** One choice: [label] ("Timed", "Up to 8"), and a second line ([detail]) when it needs one. */
data class PickOption(val label: String, val detail: String? = null)

/** Picking one of [options]: [selected] (its index; the current one, ticked) or null, and OK on one. */
data class OptionPicker(
    val title: String,
    val options: List<PickOption>,
    val selected: Int?,
    val onPick: (Int) -> Unit,
    val onCancel: () -> Unit,
)

sealed interface ParentalEvent : UiEvent {
    data object SetPinClicked : ParentalEvent
    data object AddSubAccountClicked : ParentalEvent
    data class SubAccountClicked(val subAccountId: String) : ParentalEvent
    data class PinEntered(val pin: String) : ParentalEvent
    data class NameChanged(val name: String) : ParentalEvent
    data object NameDone : ParentalEvent
    data class OptionPicked(val index: Int) : ParentalEvent
    data object Cancelled : ParentalEvent
    data object BackPressed : ParentalEvent

    /** The Trakt code panel: stop linking ([retry] false), or start again. */
    data class TraktPanelAnswered(val retry: Boolean) : ParentalEvent
}
