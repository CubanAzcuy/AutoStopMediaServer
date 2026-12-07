package gives.robert.lgtv.feature.settings.impl

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CreditsTest {

    private val json = """
        {
          "libraries": [
            {
              "uniqueId": "org.example:zeta",
              "artifactVersion": "2.0.0",
              "name": "Zeta",
              "website": "https://zeta.example",
              "licenses": ["MIT"]
            },
            {
              "uniqueId": "org.example:alpha",
              "artifactVersion": "1.0.0",
              "name": "alpha",
              "licenses": ["Apache-2.0", "MIT"]
            }
          ],
          "licenses": {
            "MIT": { "name": "MIT License", "spdxId": "MIT", "content": "MIT TEXT", "hash": "MIT" },
            "Apache-2.0": { "name": "Apache License 2.0", "spdxId": "Apache-2.0", "content": "APACHE TEXT", "hash": "Apache-2.0" }
          }
        }
    """.trimIndent()

    @Test
    fun `libraries and the native ones are sorted by name ignoring case`() {
        assertEquals(listOf("alpha", "Gemma 3 1B (GGUF)", "llama.cpp", "Zeta"), openSourceCredits(json).map { it.name })
    }

    @Test
    fun `detail shows version and license ids`() {
        val zeta = openSourceCredits(json).single { it.name == "Zeta" }
        assertEquals("2.0.0 · MIT", zeta.detail)
        assertEquals("https://zeta.example", zeta.url)
    }

    @Test
    fun `notice holds the full text of every license`() {
        val alpha = openSourceCredits(json).single { it.name == "alpha" }
        assertTrue(alpha.notice.contains("APACHE TEXT"))
        assertTrue(alpha.notice.contains("MIT TEXT"))
    }

    @Test
    fun `art credits Vecteezy`() {
        assertTrue(ArtCredits.any { "Vecteezy" in it.detail && it.url == "https://www.vecteezy.com" })
    }
}
