package gives.robert.lgtv.sdk.jellyfin

// A blurhash's first colour is the picture's average: characters 2–5, base 83, as 0xRRGGBB.
// See https://github.com/woltapp/blurhash (Algorithm.md).

private const val BASE83 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz#$%*+,-.:;=?@[]^_{|}~"

/** The average colour of the picture this blurhash describes (0xRRGGBB), or null if it's malformed. */
internal fun String.blurHashAverage(): Int? {
    if (length < 6) return null
    var value = 0
    for (character in substring(2, 6)) {
        val digit = BASE83.indexOf(character)
        if (digit < 0) return null
        value = value * 83 + digit
    }
    return value and 0xFFFFFF
}
