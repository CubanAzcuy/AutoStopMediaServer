package gives.robert.lgtv.feature.accounts.impl.parental

import gives.robert.lgtv.sdk.session.SubAccountLook

/** Where a change is up to. */
internal sealed interface Step {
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
