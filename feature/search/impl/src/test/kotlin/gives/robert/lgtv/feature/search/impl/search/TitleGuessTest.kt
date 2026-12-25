package gives.robert.lgtv.feature.search.impl.search

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TitleGuessTest {

    @Test
    fun titleAndYear() {
        assertEquals(TitleGuess("The Martian", 2015), parseTitleGuess("The Martian (2015)"))
    }

    @Test
    fun decorationAndLabelsAreDropped() {
        assertEquals(TitleGuess("Con Air", 1997), parseTitleGuess("**Title: \"Con Air\" (1997)**"))
    }

    @Test
    fun noYearKeepsTheTitle() {
        assertEquals(TitleGuess("Breaking Bad", null), parseTitleGuess("Breaking Bad"))
    }

    @Test
    fun aListBecomesGuessesInOrder() {
        val answer = "Here are 5 movies:\n1. Con Air (1997)\n2. **Face/Off (1997)**\n- The Rock (1996)\n\n1. Con Air (1997)"
        assertEquals(
            listOf(TitleGuess("Con Air", 1997), TitleGuess("Face/Off", 1997), TitleGuess("The Rock", 1996)),
            parseTitleGuesses(answer),
        )
    }

    @Test
    fun talkAroundTheListIsntATitle() {
        val answer = "Sure, here are some guesses.\n**1. Con Air (1997)**\nI think it is the one with the plane\nThat description sounds a lot like a prison film.\n* Here (2024)"
        assertEquals(listOf(TitleGuess("Con Air", 1997), TitleGuess("Here", 2024)), parseTitleGuesses(answer))
        assertNull(parseTitleGuess("Okay."))
    }

    @Test
    fun atMostFiveGuesses() {
        val answer = (1..8).joinToString("\n") { number -> "Film $number (200$number)" }
        assertEquals(MAX_GUESSES, parseTitleGuesses(answer).size)
    }

    @Test
    fun anEmptyAnswerIsNoGuesses() {
        assertNull(parseTitleGuess("  "))
        assertEquals(emptyList<TitleGuess>(), parseTitleGuesses("  \n "))
    }

    @Test
    fun thePromptEndsWithTheDescription() {
        assertTrue(titlePrompt(" a heist in a dream ").endsWith("Description: a heist in a dream\nAnswer:\n"))
    }
}
