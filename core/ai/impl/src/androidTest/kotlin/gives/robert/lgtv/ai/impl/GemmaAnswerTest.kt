package gives.robert.lgtv.ai.impl

import android.util.Log
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import kotlin.time.measureTimedValue

/**
 * Runs the real model on a device: push it first, then run this test.
 * ```
 * adb push google_gemma-3-1b-it-Q4_0.gguf /data/local/tmp/
 * ANDROID_SERIAL=emulator-5554 ./gradlew :core:ai:connectedDebugAndroidTest
 * ```
 * Skipped when the file isn't there. Logs each prompt style's answer and how long it took.
 */
class GemmaAnswerTest {

    private val modelFile = File("/data/local/tmp/${Gemma3OneB.fileName}")

    private val descriptions = listOf(
        "nicolas cage on a plane full of prisoners" to "Con Air",
        "matt damon is stuck on mars and grows potatoes" to "The Martian",
        "a chemistry teacher starts making meth" to "Breaking Bad",
    )

    private val styles: Map<String, (String) -> String> = mapOf(
        "one" to { info ->
            "Name the movie or TV show from the description, the way Jellyfin and Plex can find it in a " +
                "search. Reply with only its title and year.\n\n" +
                "Description: a hacker learns reality is a simulation run by machines\nAnswer: The Matrix (1999)\n\n" +
                "Description: a clownfish crosses the ocean to find his son\nAnswer: Finding Nemo (2003)\n\n" +
                "Description: $info\nAnswer:"
        },
        "top5" to { info ->
            "Name the 5 movies or TV shows that best match the description, most likely first, the way " +
                "Jellyfin and Plex can find them in a search. One per line, as: Title (Year)\n\n" +
                "Description: a hacker learns reality is a simulation run by machines\nAnswer:\n" +
                "The Matrix (1999)\nThe Thirteenth Floor (1999)\nDark City (1998)\neXistenZ (1999)\nInception (2010)\n\n" +
                "Description: $info\nAnswer:\n"
        },
    )

    @Test
    fun namesFilmsFromDescriptions() {
        assumeTrue("push ${modelFile.name} to /data/local/tmp first", modelFile.canRead())
        val threads = (Runtime.getRuntime().availableProcessors() - 1).coerceIn(1, 4)
        val handle = LlamaBridge.nativeLoad(modelFile.absolutePath, 1024, 128, threads)
        assertTrue("model didn't load", handle != 0L)
        val right = mutableMapOf<String, Int>()
        try {
            for ((style, prompt) in styles) {
                for ((info, title) in descriptions) {
                    val (answer, took) = measureTimedValue {
                        LlamaBridge.nativeGenerate(handle, gemmaPrompt(prompt(info)).toByteArray(), if (style == "top5") 90 else 32, 0f).decodeToString().trim()
                    }
                    val correct = answer.contains(title, ignoreCase = true)
                    if (correct) right[style] = (right[style] ?: 0) + 1
                    Log.i("GemmaAnswerTest", "$style $took ${if (correct) "RIGHT" else "wrong"}: ${answer.replace("\n", " | ")}")
                }
            }
        } finally {
            LlamaBridge.nativeFree(handle)
        }
        Log.i("GemmaAnswerTest", "right per style: $right")
        assertTrue("no style got any right: $right", right.isNotEmpty())
    }
}
