package gives.robert.lgtv.feature.accounts.impl.parental

import gives.robert.lgtv.sdk.session.SubAccountLook

/** Why the owner is choosing a PIN. */
internal enum class PinReason {
    /** They picked Set PIN or Change PIN. */
    OWNER_ASKED,

    /** They're adding a sub account and have none yet: the account's steps follow. */
    ADDING_SUB_ACCOUNT,

    /** They have sub accounts and no PIN. */
    HAS_SUB_ACCOUNTS,
}

/** Where a change is up to. */
internal sealed interface Step {
    data object CurrentPin : Step
    data class NewPin(val reason: PinReason = PinReason.OWNER_ASKED) : Step
    data class ConfirmPin(val first: String, val reason: PinReason = PinReason.OWNER_ASKED) : Step

    data class SubName(val name: String) : Step
    data class SubPin(val name: String) : Step
    data class SubConfirmPin(val name: String, val first: String) : Step
    data class SubLook(val name: String, val pin: String) : Step
    data class SubTimed(val name: String, val pin: String, val look: SubAccountLook) : Step
    data class SubAge(val name: String, val pin: String, val look: SubAccountLook, val timed: Boolean) : Step

    /** A sub account's line: Look, Time limit, Age limit, Trakt or Remove account. */
    data class Change(val subAccountId: String) : Step
    data class ChangeLook(val subAccountId: String) : Step
    data class ChangeTimed(val subAccountId: String) : Step
    data class ChangeAge(val subAccountId: String) : Step

    /** Remove account was picked: is it meant? */
    data class ConfirmRemove(val subAccountId: String) : Step
}
