package gives.robert.lgtv.feature.player.impl

import androidx.media3.common.MimeTypes
import gives.robert.lgtv.sdk.api.library.SubtitleTrack

/** This track as a file for the player to load; null when it isn't one it can (no URL, or not text). */
internal fun SubtitleTrack.toSidecar(): SidecarSubtitle? {
    val address = url ?: return null
    // The URL's extension says what the server sends (Jellyfin converts); without one, the file's codec.
    val extension = address.substringBefore('?').substringAfterLast('/').substringAfterLast('.', missingDelimiterValue = "")
    val mimeType = subtitleMimeType(extension) ?: subtitleMimeType(codec.orEmpty()) ?: return null
    return SidecarSubtitle(SidecarSubtitle.ID_PREFIX + id, address, mimeType, language, title)
}

private fun subtitleMimeType(format: String): String? = when (format.lowercase()) {
    "srt", "subrip" -> MimeTypes.APPLICATION_SUBRIP
    "vtt", "webvtt" -> MimeTypes.TEXT_VTT
    "ass", "ssa" -> MimeTypes.TEXT_SSA
    else -> null
}
