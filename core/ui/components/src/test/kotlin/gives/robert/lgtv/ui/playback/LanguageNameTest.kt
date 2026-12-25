package gives.robert.lgtv.ui.playback

import java.util.Locale
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test

class LanguageNameTest {

    private val deviceLocale = Locale.getDefault()

    @Before
    fun speakEnglish() = Locale.setDefault(Locale.US)

    @After
    fun restoreLocale() = Locale.setDefault(deviceLocale)

    @Test
    fun bibliographicCodesGetTheSameNameAsTheOthers() {
        assertEquals("French", languageName("fre"))
        assertEquals("German", languageName("ger"))
        assertEquals("Chinese", languageName("chi"))
        assertEquals("Dutch", languageName("DUT"))
    }

    @Test
    fun otherCodesStillWork() {
        assertEquals("English", languageName("eng"))
        assertEquals("French", languageName("fr"))
    }

    @Test
    fun noNameForNoOrUnknownLanguage() {
        assertNull(languageName(null))
        assertNull(languageName("und"))
        assertNull(languageName("qqq"))
    }
}
