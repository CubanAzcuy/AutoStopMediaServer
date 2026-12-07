package gives.robert.lgtv.sdk.api

import java.util.UUID

/**
 * This id as a [UUID] (Jellyfin's ids). Throws IllegalArgumentException if it isn't one; inside
 * a server call (`run { … }`) that comes back as an error, not a crash.
 */
fun String.toUUID(): UUID = UUID.fromString(this)
