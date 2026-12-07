package gives.robert.lgtv.ui.format

import kotlin.time.Duration

// Durations as text, the same everywhere. Presenters make the text; screens only show it.

/** A runtime: "2h 10m", "48m". Null under a minute (nothing worth showing). */
fun Duration.hoursAndMinutes(): String? {
    val minutes = inWholeMinutes
    return when {
        minutes <= 0 -> null
        minutes >= 60 -> "${minutes / 60}h ${minutes % 60}m"
        else -> "${minutes}m"
    }
}

/** A position, like a player's clock: "1:02:10", "42:10", "0:45". */
fun Duration.clock(): String {
    val total = inWholeSeconds.coerceAtLeast(0)
    val hours = total / 3600
    val minutes = (total % 3600) / 60
    val seconds = total % 60
    return if (hours > 0) "%d:%02d:%02d".format(hours, minutes, seconds) else "%d:%02d".format(minutes, seconds)
}
