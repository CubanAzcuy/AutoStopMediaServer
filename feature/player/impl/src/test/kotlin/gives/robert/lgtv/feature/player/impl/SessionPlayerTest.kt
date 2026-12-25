package gives.robert.lgtv.feature.player.impl

import androidx.media3.common.Player
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Test

class SessionPlayerTest {

    private val calls = mutableListOf<String>()

    /** At 90 s; records the seeks that reach it. */
    private val player = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(Player::class.java)) { _, method, _ ->
        if (method.name == "getCurrentPosition") 90_000L else null.also { calls += method.name }
    } as Player

    private val session = SessionPlayer(player)

    @Test
    fun onlyForwardSeeksPassWhenRewindIsOff() {
        session.rewindAllowed = false
        session.seekBack()
        session.seekToPrevious()
        session.seekToPreviousMediaItem()
        session.seekTo(30_000)
        session.seekTo(0, 30_000)
        session.seekToDefaultPosition()
        session.seekToDefaultPosition(0)
        assertEquals(emptyList<String>(), calls)

        session.seekTo(120_000)
        session.seekForward()
        assertEquals(listOf("seekTo", "seekForward"), calls)
    }

    @Test
    fun everySeekPassesWhenRewindIsAllowed() {
        session.seekBack()
        session.seekTo(30_000)
        session.seekToDefaultPosition()
        assertEquals(listOf("seekBack", "seekTo", "seekToDefaultPosition"), calls)
    }
}
