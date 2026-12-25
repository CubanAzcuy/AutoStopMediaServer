package gives.robert.lgtv.ai.impl

import gives.robert.lgtv.ai.api.ModelStatus
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.io.IOException

class RankedLanguageModelsTest {

    @Test
    fun theHighestRankedThatCanAnswerAnswers() = runBlocking {
        val cloud = Model("cloud", priority = 100, reply = "Con Air (1997)")
        val box = Model("box", priority = 10, reply = "The Rock (1996)")

        assertEquals("Con Air (1997)", RankedLanguageModels(setOf(box, cloud)).answer("?"))
        assertEquals(0, box.asked)
    }

    @Test
    fun oneThatCantAnswerIsSkipped() = runBlocking {
        val cloud = Model("cloud", priority = 100, reply = "Con Air (1997)", canAnswer = false)
        val box = Model("box", priority = 10, reply = "The Rock (1996)")

        assertEquals("The Rock (1996)", RankedLanguageModels(setOf(cloud, box)).answer("?"))
        assertEquals(0, cloud.asked)
    }

    @Test
    fun aFailureAsksTheNext() = runBlocking {
        val cloud = Model("cloud", priority = 100, failure = IOException("offline"))
        val box = Model("box", priority = 10, reply = "The Rock (1996)")

        assertEquals("The Rock (1996)", RankedLanguageModels(setOf(cloud, box)).answer("?"))
        assertEquals(1, cloud.asked)
    }

    @Test
    fun aBlankAnswerAsksTheNext() = runBlocking {
        val cloud = Model("cloud", priority = 100, reply = "  ")
        val box = Model("box", priority = 10, reply = "The Rock (1996)")

        assertEquals("The Rock (1996)", RankedLanguageModels(setOf(cloud, box)).answer("?"))
        assertEquals(1, cloud.asked)
    }

    @Test
    fun aMissingNativeLibraryAsksTheNext() = runBlocking {
        val broken = Model("broken", priority = 100, failure = UnsatisfiedLinkError("no library"))
        val box = Model("box", priority = 10, reply = "The Rock (1996)")

        assertEquals("The Rock (1996)", RankedLanguageModels(setOf(broken, box)).answer("?"))
    }

    @Test
    fun nobodyAnsweringIsNull() = runBlocking {
        val cloud = Model("cloud", priority = 100, reply = null)
        val box = Model("box", priority = 10, failure = IllegalStateException("not loaded"))

        assertNull(RankedLanguageModels(setOf(cloud, box)).answer("?"))
    }

    @Test
    fun theDownloadingModelIsWhatTheAppDownloads() {
        val cloud = Model("cloud", priority = 100)
        val box = Model("box", priority = 10, downloadBytes = 700)
        val models = RankedLanguageModels(setOf(cloud, box))

        assertEquals("box", models.displayName)
        assertEquals(700L, models.downloadBytes)
    }

    private class Model(
        override val displayName: String,
        override val priority: Int,
        private val reply: String? = null,
        private val failure: Throwable? = null,
        override val canAnswer: Boolean = true,
        override val downloadBytes: Long = 0,
    ) : RankedLanguageModel {
        var asked = 0
        override val status = MutableStateFlow<ModelStatus>(ModelStatus.Ready)
        override fun startDownload() = Unit
        override suspend fun unload() = Unit
        override suspend fun answer(instruction: String, maxTokens: Int, temperature: Float): String? {
            asked++
            failure?.let { throw it }
            return reply
        }
    }
}
