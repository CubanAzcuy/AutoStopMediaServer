package gives.robert.lgtv.feature.player.impl

import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import app.cash.molecule.RecompositionMode
import app.cash.molecule.moleculeFlow
import java.lang.reflect.Proxy
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class FallBackWhenUnplayableTest {

    private val listeners = mutableListOf<Player.Listener>()
    private val selected = mutableListOf<Int>()
    private val failed = mutableListOf<Int>()

    /** Only keeps its listeners. */
    private val player = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(Player::class.java)) { proxy, method, args ->
        when (method.name) {
            "addListener" -> {
                listeners += args[0] as Player.Listener
                null
            }
            "hashCode" -> System.identityHashCode(proxy)
            "equals" -> proxy === args[0]
            "toString" -> "player"
            else -> null
        }
    } as Player

    private val error = PlaybackException(null, null, PlaybackException.ERROR_CODE_DECODER_INIT_FAILED)

    private fun TestScope.fail(playing: Int) {
        val options = List(2) { index -> StreamOption("Stream $index", "", selected = index == playing) }
        backgroundScope.launch {
            moleculeFlow(RecompositionMode.Immediate) {
                FallBackWhenUnplayable(player, options, onStreamSelected = { selected += it }, onFailed = { failed += it })
            }.collect {}
        }
        runCurrent()
        listeners.single().onPlayerError(error)
    }

    @Test
    fun theNextOptionIsTried() = runTest {
        fail(playing = 0)
        assertEquals(listOf(1), selected)
        assertEquals(emptyList<Int>(), failed)
    }

    @Test
    fun theLastOptionsFailureIsTold() = runTest {
        fail(playing = 1)
        assertEquals(emptyList<Int>(), selected)
        assertEquals(listOf(PlaybackException.ERROR_CODE_DECODER_INIT_FAILED), failed)
    }
}
