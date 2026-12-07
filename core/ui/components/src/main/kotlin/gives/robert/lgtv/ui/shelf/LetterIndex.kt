package gives.robert.lgtv.ui.shelf

import java.text.Normalizer

// Where each letter starts in an A–Z list, for the letter rail beside it (LetterRail). Made by the
// presenter once the list loads: letterIndexOf(items.map { item -> item.sortName }).

/** The rail's first spot: everything that isn't A–Z (numbers, symbols). It always jumps to the top. */
const val NON_LETTER = '#'

/** The rail's spots, in order: [NON_LETTER] then A to Z. */
val RailLetters: List<Char> = listOf(NON_LETTER) + ('A'..'Z')

/** Where a rail spot jumps to: the list [index] to show. [hasItems]: false when no title starts with it. */
data class LetterStart(val index: Int, val hasItems: Boolean)

/** Every one of [RailLetters] and where it starts, in rail order. */
typealias LetterIndex = Map<Char, LetterStart>

/**
 * Where each of [RailLetters] starts in [sortNames] (already A–Z, as `fetchAll` returns them).
 * [NON_LETTER] is always the top of the list. A letter no title starts with jumps to the next
 * letter that has some (or the end of the list), so every spot on the rail goes somewhere.
 */
fun letterIndexOf(sortNames: List<String>): LetterIndex {
    val firstIndex = mutableMapOf<Char, Int>()
    sortNames.forEachIndexed { index, sortName ->
        letterOf(sortName)?.let { letter -> firstIndex.putIfAbsent(letter, index) }
    }
    var nextStart = (sortNames.size - 1).coerceAtLeast(0)
    // From Z back to A: a letter without titles takes the start of the one after it.
    val letters = ('Z' downTo 'A').map { letter ->
        val start = firstIndex[letter]
        if (start != null) nextStart = start
        letter to LetterStart(index = start ?: nextStart, hasItems = start != null)
    }.reversed()
    return mapOf(NON_LETTER to LetterStart(index = 0, hasItems = sortNames.isNotEmpty())) + letters
}

/** The letter [sortName] files under: its first letter without accents ("Élite" → E), or null when it isn't A–Z. */
fun letterOf(sortName: String): Char? {
    val first = sortName.firstOrNull() ?: return null
    val plain = Normalizer.normalize(first.toString(), Normalizer.Form.NFD).first().uppercaseChar()
    return plain.takeIf { it in 'A'..'Z' }
}
