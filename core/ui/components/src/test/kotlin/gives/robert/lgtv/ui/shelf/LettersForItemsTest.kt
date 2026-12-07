package gives.robert.lgtv.ui.shelf

import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.MediaItem
import org.junit.Assert.assertEquals
import org.junit.Test

class LettersForItemsTest {

    @Test
    fun eachLetterPointsAtItsFirstTitle() {
        val indexes = getIndexesForLetters(movies("Arrival", "Avatar", "Batman", "Dune"))

        assertEquals(0, indexes['a'])
        assertEquals(2, indexes['b'])
        assertEquals(3, indexes['d'])
    }

    @Test
    fun lettersWithNoTitlesAreMinusOne() {
        val indexes = getIndexesForLetters(movies("Arrival", "Dune"))

        assertEquals(-1, indexes['b'])
        assertEquals(-1, indexes['z'])
    }

    @Test
    fun usesTheSortNameNotTheTitle() {
        val batman = movie(name = "The Batman", sortName = "Batman")

        val indexes = getIndexesForLetters(listOf(batman))

        assertEquals(0, indexes['b'])
        assertEquals(-1, indexes['t'])
    }

    @Test
    fun upperAndLowerCaseAreTheSameLetter() {
        val indexes = getIndexesForLetters(movies("arrival", "Avatar"))

        assertEquals(0, indexes['a'])
    }

    @Test
    fun anEmptySortNameDoesNotCrash() {
        val indexes = getIndexesForLetters(movies("", "Arrival"))

        assertEquals(1, indexes['a'])
    }

    @Test
    fun numbersAllGoUnderOneHash() {
        val indexes = getIndexesForLetters(movies("2001: A Space Odyssey", "300", "Arrival"))

        assertEquals(('a'..'z').toSet() + '#', indexes.keys)
    }

    @Test
    fun noHashWithoutNumbers() {
        val indexes = getIndexesForLetters(movies("Arrival", "Dune"))

        assertEquals(('a'..'z').toSet(), indexes.keys)
    }

    @Test
    fun accentedTitlesGoUnderTheirPlainLetter() {
        val indexes = getIndexesForLetters(movies("Élite", "Fargo"))

        assertEquals(0, indexes['e'])
    }

    @Test
    fun anEmptyListHasEveryLetterAtMinusOne() {
        val indexes = getIndexesForLetters(emptyList())

        assertEquals(26, indexes.size)
        assertEquals(setOf(-1), indexes.values.toSet())
    }

    private fun movies(vararg sortNames: String) = sortNames.mapIndexed { index, sortName -> movie(id = "$index", name = sortName) }

    private fun movie(id: String = "1", name: String, sortName: String = name) =
        MediaItem(id = id, name = name, year = null, type = ItemType.MOVIE, libraryId = null, sortName = sortName)
}
