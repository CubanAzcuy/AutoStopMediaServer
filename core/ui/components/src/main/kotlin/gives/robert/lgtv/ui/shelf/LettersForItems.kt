package gives.robert.lgtv.ui.shelf

import gives.robert.lgtv.sdk.api.library.MediaItem
import java.text.Normalizer

/**
 * Where each letter a–z first appears in [items] (already A–Z by sort name), or -1 when no title
 * starts with it. Shared by Movies and Shows. See LettersForItemsTest for what it should do.
 */
fun getIndexesForLetters(items: List<MediaItem>): Map<Char, Int> {

    val hasNumbers = items.any { item ->
        val name = try {
            item.sortName
        } catch (_: Exception) {
            item.name
        }
        name.isNumeric()
    }


    val map = if (hasNumbers) {
        (mapOf('#' to -1) + ('a'..'z').associateWith { -1 }).toMutableMap()
    } else {
        ('a'..'z').associateWith { -1 }.toMutableMap()
    }

    items.forEachIndexed { index, item ->
        try {
            val (char, approval) = shouldAdd(item.sortName, map)
            if (approval) {
                map[char] = index
            }
        } catch (unreadable: Exception) {
            try {
                val (char, approval) = shouldAdd(item.name, map)
                if (approval) {
                    map[char] = index
                }
            } catch (unreadable: Exception) {
                //no-op
            }
        }
    }
    return map
}

private fun String.isNumeric(): Boolean {
    this.forEach {
        if (it.isNumeric()) return true
    }
    return false
}

private fun Char.isNumeric(): Boolean {
    return '0' == this || '1' == this || '2' == this || '3' == this || '4' == this || '5' == this || '6' == this || '7' == this || '8' == this || '9' == this
}

private fun shouldAdd(name: String, map: Map<Char, Int>): Pair<Char, Boolean> {
    val char = name.lowercase().take(1).single().removeAccent()
    return if (map.contains(char) && map[char]!! == -1) {
        Pair(char, true)
    } else {
        Pair(char, false)
    }
}

fun Char.removeAccent(): Char {
    val normalized = Normalizer.normalize(this.toString(), Normalizer.Form.NFD)
    return normalized.first()
}
