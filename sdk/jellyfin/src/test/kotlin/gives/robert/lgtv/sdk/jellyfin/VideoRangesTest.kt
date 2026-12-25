package gives.robert.lgtv.sdk.jellyfin

import android.view.Display
import org.jellyfin.sdk.model.api.VideoRangeType
import org.junit.Assert.assertEquals
import org.junit.Test

class VideoRangesTest {

    @Test
    fun anSdrScreenTakesOnlyWhatIsSdr() {
        assertEquals(listOf(VideoRangeType.SDR, VideoRangeType.DOVI_WITH_SDR), videoRanges(emptySet(), dolbyVision = false))
    }

    @Test
    fun anHdr10ScreenAlsoTakesDolbyVisionWithAnHdr10Base() {
        assertEquals(
            listOf(VideoRangeType.SDR, VideoRangeType.DOVI_WITH_SDR, VideoRangeType.HDR10, VideoRangeType.DOVI_WITH_HDR10),
            videoRanges(setOf(Display.HdrCapabilities.HDR_TYPE_HDR10), dolbyVision = false),
        )
    }
}
