package gives.robert.lgtv.sdk.jellyfin

import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.DolbyVision
import gives.robert.lgtv.sdk.api.library.DynamicRange
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.Resolution
import gives.robert.lgtv.sdk.api.library.SpatialAudio
import gives.robert.lgtv.sdk.api.library.SubtitleTrack
import gives.robert.lgtv.sdk.api.library.VideoTrack
import org.jellyfin.sdk.model.api.AudioSpatialFormat
import org.jellyfin.sdk.model.api.ItemFields
import org.jellyfin.sdk.model.api.MediaSourceInfo
import org.jellyfin.sdk.model.api.MediaStream
import org.jellyfin.sdk.model.api.MediaStreamType
import org.jellyfin.sdk.model.api.VideoRangeType

/**
 * The fields lists ask for: the metadata, plus the media sources and their streams, so cards can
 * show resolution and HDR (MediaItem.versions). Heavier than metadata alone, but a shelf or page
 * of items is still one request.
 */
internal val LIST_FIELDS = listOf(
    ItemFields.SORT_NAME, ItemFields.OVERVIEW, ItemFields.ORIGINAL_TITLE, ItemFields.TAGLINES, ItemFields.GENRES,
    ItemFields.MEDIA_SOURCES, ItemFields.MEDIA_STREAMS, ItemFields.PROVIDER_IDS,
)

/**
 * One media source → [MediaVersion]. Track ids are Jellyfin stream indexes (what playback's
 * `AudioStreamIndex` / `SubtitleStreamIndex` take); the version id is the media source id.
 */
internal fun MediaSourceInfo.toMediaVersion(): MediaVersion {
    val streams = mediaStreams.orEmpty()
    val video = streams.firstOrNull { it.type == MediaStreamType.VIDEO }?.toVideoTrack()
    return MediaVersion(
        id = id.orEmpty(),
        name = name?.takeIf { it.isNotBlank() } ?: video?.describe() ?: "Version",
        container = container,
        bitrateBps = bitrate?.toLong(),
        video = video,
        audio = streams.filter { it.type == MediaStreamType.AUDIO }.map { it.toAudioTrack() },
        subtitles = streams.filter { it.type == MediaStreamType.SUBTITLE }.map { it.toSubtitleTrack() },
    )
}

private fun MediaStream.toVideoTrack(): VideoTrack {
    // Jellyfin's VideoRangeType names the layer and its fallback together (e.g. DOVI_WITH_HDR10 = a
    // Dolby Vision layer over an HDR10 base, profile 8.1).
    fun dv(fallback: DynamicRange?, enhancementLayer: Boolean = false) =
        DolbyVision(profile = dvProfile, level = dvLevel, fallback = fallback, hasEnhancementLayer = enhancementLayer)
    val (range, dolbyVision) = when (videoRangeType) {
        VideoRangeType.HDR10 -> DynamicRange.HDR10 to null
        VideoRangeType.HDR10_PLUS -> DynamicRange.HDR10_PLUS to null
        VideoRangeType.HLG -> DynamicRange.HLG to null
        VideoRangeType.DOVI -> DynamicRange.DOLBY_VISION to dv(fallback = null)
        VideoRangeType.DOVI_WITH_HDR10 -> DynamicRange.DOLBY_VISION to dv(DynamicRange.HDR10)
        VideoRangeType.DOVI_WITH_HDR10_PLUS -> DynamicRange.DOLBY_VISION to dv(DynamicRange.HDR10_PLUS)
        VideoRangeType.DOVI_WITH_HLG -> DynamicRange.DOLBY_VISION to dv(DynamicRange.HLG)
        VideoRangeType.DOVI_WITH_SDR -> DynamicRange.DOLBY_VISION to dv(DynamicRange.SDR)
        VideoRangeType.DOVI_WITH_EL -> DynamicRange.DOLBY_VISION to dv(DynamicRange.HDR10, enhancementLayer = true)
        VideoRangeType.DOVI_WITH_ELHDR10_PLUS -> DynamicRange.DOLBY_VISION to dv(DynamicRange.HDR10_PLUS, enhancementLayer = true)
        // Dolby Vision metadata Jellyfin couldn't use: the profile says what's there, no known fallback.
        VideoRangeType.DOVI_INVALID -> DynamicRange.DOLBY_VISION to dv(fallback = null)
        VideoRangeType.SDR, VideoRangeType.UNKNOWN, null -> DynamicRange.SDR to null
    }
    return VideoTrack(
        id = index.toString(),
        codec = codec,
        width = width,
        height = height,
        resolution = Resolution.from(width, height),
        range = range,
        dolbyVision = dolbyVision,
    )
}

private fun MediaStream.toAudioTrack() = AudioTrack(
    id = index.toString(),
    language = language,
    title = title?.takeIf { it.isNotBlank() } ?: displayTitle,
    codec = codec,
    channels = channels,
    layout = channelLayout,
    spatial = when (audioSpatialFormat) {
        AudioSpatialFormat.DOLBY_ATMOS -> SpatialAudio.DOLBY_ATMOS
        AudioSpatialFormat.DTSX -> SpatialAudio.DTS_X
        else -> null
    },
    isDefault = isDefault,
)

private fun MediaStream.toSubtitleTrack() = SubtitleTrack(
    id = index.toString(),
    language = language,
    title = title?.takeIf { it.isNotBlank() } ?: displayTitle,
    codec = codec,
    isDefault = isDefault,
    isForced = isForced,
    isExternal = isExternal,
)

