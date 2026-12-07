package gives.robert.lgtv.data.library.impl.repository

import gives.robert.lgtv.data.library.api.ItemChoice
import gives.robert.lgtv.data.library.api.Picks
import gives.robert.lgtv.data.library.api.choiceOf
import gives.robert.lgtv.data.library.api.picksFor
import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.SubtitleTrack
import org.junit.Assert.assertEquals
import org.junit.Test

class PicksTest {
    @Test
    fun picksFollowTheLanguageIntoAnotherVersion() {
        val hdVersion = MediaVersion(
            id = "hd", name = "1080p",
            audio = listOf(AudioTrack("1", "eng", isDefault = true), AudioTrack("2", "jpn")),
            subtitles = listOf(SubtitleTrack("3", "eng")),
        )
        val uhd = MediaVersion(
            id = "uhd", name = "4K",
            audio = listOf(AudioTrack("7", "jpn"), AudioTrack("8", "eng", isDefault = true)),
            subtitles = listOf(SubtitleTrack("9", "eng")),
        )
        val choice = choiceOf(listOf(hdVersion), "hd", audioId = "2", subtitleId = "3")
        assertEquals(ItemChoice("hd", "2", "jpn", "3", "eng"), choice)
        assertEquals(Picks("hd", "2", "3"), choice.picksFor(listOf(hdVersion, uhd)))
        // The file's gone: the first version, same languages.
        assertEquals(Picks("uhd", "7", "9"), choice.picksFor(listOf(uhd)))
        // Subtitles turned off stay off; nothing saved: the server's defaults.
        assertEquals(Picks("uhd", "7", null), choice.copy(subtitleId = null, subtitleLanguage = null).picksFor(listOf(uhd)))
        assertEquals(Picks("hd", "1", null), null.picksFor(listOf(hdVersion)))
    }
}
