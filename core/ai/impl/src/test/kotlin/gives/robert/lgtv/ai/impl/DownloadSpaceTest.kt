package gives.robert.lgtv.ai.impl

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DownloadSpaceTest {

    @Test
    fun aDownloadNeedsItsSizeAndSomeToSpare() {
        assertNull(spaceShortfall(sizeBytes = 2_000_000_000, reusableBytes = 0, availableBytes = 2_200_000_000))
        assertEquals(
            "Not enough free space: needs 2.2 GB",
            spaceShortfall(sizeBytes = 2_000_000_000, reusableBytes = 0, availableBytes = 2_100_000_000),
        )
        // What's already downloaded isn't needed again.
        assertNull(spaceShortfall(sizeBytes = 2_000_000_000, reusableBytes = 1_500_000_000, availableBytes = 800_000_000))
    }
}
