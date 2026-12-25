package gives.robert.lgtv.sdk.plex

import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.DolbyVision
import gives.robert.lgtv.sdk.api.library.DynamicRange
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.Resolution
import gives.robert.lgtv.sdk.api.library.SpatialAudio
import gives.robert.lgtv.sdk.api.library.SubtitleTrack
import gives.robert.lgtv.sdk.api.library.VideoTrack
import gives.robert.lgtv.sdk.plex.http.PlexMedia
import gives.robert.lgtv.sdk.plex.http.PlexStream

private const val VIDEO = 1

private const val AUDIO = 2

private const val SUBTITLE = 3

/**
 * One Plex Media (a file / edition) → [MediaVersion]. The version id is the media id; track ids are
 * Plex stream ids (what playback's audioStreamID / subtitleStreamID take). A multi-part file
 * (CD1, CD2) plays its first part only, so its tracks are that part's. [fileUrl] makes a stream's
 * key (a separate subtitle file's download path) into a full URL.
 */
internal fun PlexMedia.toMediaVersion(fileUrl: (String) -> String): MediaVersion {
    val streams = part.firstOrNull()?.stream.orEmpty()
    // Lists (on deck, recently added, a library page) send each Media without its streams: then
    // the video is made from the Media's own size, so resolution still shows (HDR needs streams,
    // so it reads as SDR until `details`).
    val video = streams.firstOrNull { it.streamType == VIDEO }?.toVideoTrack(this) ?: sizeOnlyVideo()
    return MediaVersion(
        id = id.toString(),
        name = video?.describe() ?: videoResolution ?: "Version",
        container = container,
        // Plex gives kbps.
        bitrateBps = bitrate?.let { it * 1000L },
        video = video,
        audio = streams.filter { it.streamType == AUDIO }.map { it.toAudioTrack() },
        subtitles = streams.filter { it.streamType == SUBTITLE }.map { it.toSubtitleTrack(fileUrl) },
    )
}

private fun PlexStream.toVideoTrack(media: PlexMedia): VideoTrack {
    val width = width ?: media.width
    val height = height ?: media.height
    // HDR10+ has no field of its own; Plex names it in the stream's title.
    val names = listOfNotNull(displayTitle, extendedDisplayTitle).joinToString(" ")
    val base = when {
        colorTrc == "arib-std-b67" -> DynamicRange.HLG
        colorTrc == "smpte2084" && names.contains("HDR10+", ignoreCase = true) -> DynamicRange.HDR10_PLUS
        colorTrc == "smpte2084" -> DynamicRange.HDR10
        else -> DynamicRange.SDR
    }
    val dolbyVision = if (doviPresent) {
        DolbyVision(
            profile = doviProfile,
            level = doviLevel,
            // The base layer a screen without Dolby Vision shows.
            fallback = when (doviBlCompatId) {
                1, 6 -> if (base == DynamicRange.HDR10_PLUS) DynamicRange.HDR10_PLUS else DynamicRange.HDR10
                2 -> DynamicRange.SDR
                4 -> DynamicRange.HLG
                else -> null
            },
            hasEnhancementLayer = doviElPresent,
        )
    } else {
        null
    }
    return VideoTrack(
        id = id.toString(),
        codec = codec,
        width = width,
        height = height,
        resolution = Resolution.from(width, height),
        range = if (dolbyVision != null) DynamicRange.DOLBY_VISION else base,
        dolbyVision = dolbyVision,
    )
}

private fun PlexStream.toAudioTrack(): AudioTrack {
    val names = listOfNotNull(displayTitle, extendedDisplayTitle, title).joinToString(" ")
    return AudioTrack(
        id = id.toString(),
        language = languageCode ?: language,
        title = title?.takeIf { it.isNotBlank() } ?: extendedDisplayTitle ?: displayTitle,
        codec = codec,
        channels = channels,
        layout = audioChannelLayout?.substringBefore('('),
        // Plex has no field for these; it names them in the stream's title.
        spatial = when {
            names.contains("Atmos", ignoreCase = true) -> SpatialAudio.DOLBY_ATMOS
            names.contains("DTS:X", ignoreCase = true) || names.contains("DTS-X", ignoreCase = true) -> SpatialAudio.DTS_X
            else -> null
        },
        isDefault = default,
    )
}

private fun PlexStream.toSubtitleTrack(fileUrl: (String) -> String) = SubtitleTrack(
    id = id.toString(),
    language = languageCode ?: language,
    title = title?.takeIf { it.isNotBlank() } ?: extendedDisplayTitle ?: displayTitle,
    codec = codec,
    isDefault = default,
    isForced = forced,
    isExternal = key != null,
    // Plex sends the file as it is. No token in the URL: it goes as a header.
    url = key?.takeIf { codec?.lowercase() in SubtitleTrack.TEXT_CODECS }?.let(fileUrl),
)

/** A video track from the Media alone (no stream): its size, or its resolution label ("4k", "1080"). */
private fun PlexMedia.sizeOnlyVideo(): VideoTrack? {
    val fromSize = Resolution.from(width, height)
    val resolution = if (fromSize != Resolution.UNKNOWN) fromSize else when (videoResolution?.lowercase()) {
        "4k" -> Resolution.UHD_4K
        "1080" -> Resolution.FHD_1080P
        "720" -> Resolution.HD_720P
        "480", "576", "sd" -> Resolution.SD
        else -> return null
    }
    return VideoTrack(id = "", width = width, height = height, resolution = resolution)
}
