package gives.robert.lgtv.feature.start.impl

import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview
import gives.robert.lgtv.ui.TvPreviewSurface

private val previewLines = listOf(
    "// SYNCING PARALLEL TIMELINES...",
    "// WARMING UP THE PROJECTOR...",
    "// UNLOCKING DIGITAL DIMENSIONS...",
    "// BUFFERING THE MULTIVERSE...",
    "// ROLLING OPENING CREDITS...",
    "// LOCATING THE REMOTE...",
    BootLines.LAST,
)

/** The boot log frozen part-way: two lines done, the third being typed. Fixed, so screenshots match every run. */
@Preview(name = "Start, mid boot", widthDp = 960, heightDp = 540)
@Composable
internal fun StartPreview() {
    TvPreviewSurface { BootScreen(lines = previewLines, done = 2, typed = 20) }
}
