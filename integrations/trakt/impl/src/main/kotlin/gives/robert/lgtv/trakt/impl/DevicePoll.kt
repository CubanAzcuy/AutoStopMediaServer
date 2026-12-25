package gives.robert.lgtv.trakt.impl

/** What Trakt's answer to a device-code poll means. */
internal sealed interface DevicePoll {
    /** The answer carries the tokens. */
    data object Approved : DevicePoll

    /** The code hasn't been entered yet. */
    data object Pending : DevicePoll

    /** Polling too fast. */
    data object SlowDown : DevicePoll

    data class Failed(val message: String) : DevicePoll
}

/** Trakt's device flow, by HTTP status. */
internal fun devicePollOf(status: Int): DevicePoll = when (status) {
    200 -> DevicePoll.Approved
    400 -> DevicePoll.Pending
    404 -> DevicePoll.Failed("Invalid device code")
    409 -> DevicePoll.Failed("Code already used")
    410 -> DevicePoll.Failed("Code expired, start sign-in again")
    403, 418 -> DevicePoll.Failed("Access denied by user")
    429 -> DevicePoll.SlowDown
    else -> DevicePoll.Failed("Trakt returned $status while polling")
}
