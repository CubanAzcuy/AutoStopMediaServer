package gives.robert.lgtv.feature.gallery.impl

import app.cash.paparazzi.DeviceConfig
import app.cash.paparazzi.Paparazzi
import com.android.resources.Density
import com.android.resources.ScreenOrientation
import org.junit.Rule
import org.junit.Test

/** 1080p Android TV: landscape, TV density (213 dpi). */
private val TV_1080P = DeviceConfig.PIXEL_5.copy(
    screenWidth = 1920,
    screenHeight = 1080,
    density = Density.TV,
    orientation = ScreenOrientation.LANDSCAPE,
)

class GalleryScreenshotTest {
    @get:Rule
    val paparazzi = Paparazzi(deviceConfig = TV_1080P)

    @Test
    fun gallery() {
        paparazzi.snapshot { ComponentGalleryPreview() }
    }

    /** One snapshot per demo screen, named after the demo. */
    @Test
    fun demos() {
        Demo.entries.forEach { demo ->
            paparazzi.snapshot(name = demo.name) { ComponentDemoPreview(demo) }
        }
    }
}
