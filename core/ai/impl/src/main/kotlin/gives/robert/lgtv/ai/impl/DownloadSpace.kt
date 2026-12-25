package gives.robert.lgtv.ai.impl

import java.util.Locale

/** Left free beside a download. */
private const val SPARE_BYTES = 200_000_000L

private const val BYTES_PER_GIGABYTE = 1e9

/**
 * What to say when a file of [sizeBytes], with [reusableBytes] of it (or of room for it) already on
 * the box, doesn't fit in [availableBytes] with some to spare; null when it fits.
 */
internal fun spaceShortfall(sizeBytes: Long, reusableBytes: Long, availableBytes: Long): String? {
    val needed = (sizeBytes - reusableBytes).coerceAtLeast(0) + SPARE_BYTES
    if (availableBytes >= needed) return null
    return "Not enough free space: needs %.1f GB".format(Locale.US, needed / BYTES_PER_GIGABYTE)
}
