package gives.robert.lgtv.ai.impl

import org.junit.Assert.assertEquals
import org.junit.Test

class ModelChoiceTest {

    private val gigabyte = 1024L * 1024 * 1024

    @Test
    fun aBig64BitBoxGetsFourB() {
        assertEquals(Gemma3FourB, modelFor(is64Bit = true, totalMemoryBytes = 8 * gigabyte))
    }

    @Test
    fun theShieldGetsOneB() {
        // 64-bit, but 3 GB: 4B wouldn't fit beside Android.
        assertEquals(Gemma3OneB, modelFor(is64Bit = true, totalMemoryBytes = 3 * gigabyte))
    }

    @Test
    fun a32BitAppAlwaysGetsOneB() {
        assertEquals(Gemma3OneB, modelFor(is64Bit = false, totalMemoryBytes = 8 * gigabyte))
    }
}
