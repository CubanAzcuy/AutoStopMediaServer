package gives.robert.lgtv.sdk.api.library

/**
 * One file / edition of an item (e.g. "4K Dolby Vision" and "1080p"), with its tracks. The ids are
 * what playback asks the server for: [id] picks the version, a track's id picks that track.
 */
data class MediaVersion(
    /** Picks this version for playback (Jellyfin: media source id; Plex: media id). */
    val id: String,
    /** The server's name for it, or one made from the video ("4K Dolby Vision P8"). */
    val name: String,
    /** The file format ("mkv", "mp4"). */
    val container: String? = null,
    val bitrateBps: Long? = null,
    /** The main video track; null for a file the server couldn't read. */
    val video: VideoTrack? = null,
    val audio: List<AudioTrack> = emptyList(),
    val subtitles: List<SubtitleTrack> = emptyList(),
)

data class VideoTrack(
    /** Picks this track for playback (Jellyfin: stream index; Plex: stream id). */
    val id: String,
    val codec: String? = null,
    val width: Int? = null,
    val height: Int? = null,
    val resolution: Resolution = Resolution.from(width, height),
    val range: DynamicRange = DynamicRange.SDR,
    /** Set when [range] is Dolby Vision: its profile and what it falls back to. */
    val dolbyVision: DolbyVision? = null,
) {
    /** Any HDR (HDR10, HDR10+, HLG or Dolby Vision). */
    val isHdr: Boolean get() = range != DynamicRange.SDR

    /** A plain name for it, for a version the server didn't name: "4K Dolby Vision P8", "1080p HDR10". */
    fun describe(): String = buildString {
        append(
            when (resolution) {
                Resolution.UHD_4K -> "4K"
                Resolution.FHD_1080P -> "1080p"
                Resolution.HD_720P -> "720p"
                Resolution.SD -> "SD"
                Resolution.UNKNOWN -> "Video"
            },
        )
        when (range) {
            DynamicRange.SDR -> Unit
            DynamicRange.HDR10 -> append(" HDR10")
            DynamicRange.HDR10_PLUS -> append(" HDR10+")
            DynamicRange.HLG -> append(" HLG")
            DynamicRange.DOLBY_VISION -> {
                append(" Dolby Vision")
                dolbyVision?.profile?.let { append(" P$it") }
            }
        }
    }
}

/** The video's size class, from its width and height (a 3840×1600 scope film is still 4K). */
enum class Resolution {
    UHD_4K, FHD_1080P, HD_720P, SD, UNKNOWN;

    companion object {
        fun from(width: Int?, height: Int?): Resolution = when {
            width == null && height == null -> UNKNOWN
            (width ?: 0) >= 3200 || (height ?: 0) >= 2000 -> UHD_4K
            (width ?: 0) >= 1700 || (height ?: 0) >= 1000 -> FHD_1080P
            (width ?: 0) >= 1200 || (height ?: 0) >= 700 -> HD_720P
            else -> SD
        }
    }
}

/** The video's dynamic range. Dolby Vision details (profile, fallback) are in [DolbyVision]. */
enum class DynamicRange { SDR, HDR10, HDR10_PLUS, HLG, DOLBY_VISION }

/**
 * Which Dolby Vision. [profile] (5, 7, 8…) decides what the TV can play: 5 has no fallback, 7 has
 * an enhancement layer, 8 carries an HDR10 / HLG / SDR base. [fallback] is that base, shown on a
 * screen without Dolby Vision; null when there's none (profile 5) or the server doesn't say.
 */
data class DolbyVision(
    val profile: Int? = null,
    val level: Int? = null,
    val fallback: DynamicRange? = null,
    /** Has a profile 7 enhancement layer (most TVs and players ignore it). */
    val hasEnhancementLayer: Boolean = false,
)

data class AudioTrack(
    /** Picks this track for playback (Jellyfin: stream index; Plex: stream id). */
    val id: String,
    /** ISO 639 code ("eng", "jpn"). */
    val language: String? = null,
    /** The track's own name, or the server's description ("English - Dolby TrueHD 7.1 - Default"). */
    val title: String? = null,
    val codec: String? = null,
    val channels: Int? = null,
    /** "5.1", "7.1", "stereo"… */
    val layout: String? = null,
    /** Atmos / DTS:X on top of the codec, if any. */
    val spatial: SpatialAudio? = null,
    val isDefault: Boolean = false,
)

enum class SpatialAudio { DOLBY_ATMOS, DTS_X }

data class SubtitleTrack(
    /** Picks this track for playback (Jellyfin: stream index; Plex: stream id). */
    val id: String,
    val language: String? = null,
    val title: String? = null,
    /** "srt", "ass", "pgssub"… (image formats like PGS need burning in on some players). */
    val codec: String? = null,
    val isDefault: Boolean = false,
    /** Only the foreign-language parts ("forced" subtitles). */
    val isForced: Boolean = false,
    /** A separate file next to the video, not inside it. */
    val isExternal: Boolean = false,
    /** Where to fetch a subtitle kept in a separate file (absolute, with no token in it); null for one inside the video file. */
    val url: String? = null,
) {
    companion object {
        /** The [codec]s that are text: a separate file of one of these can be fetched and drawn by the player. */
        val TEXT_CODECS = setOf("srt", "subrip", "vtt", "webvtt", "ass", "ssa")
    }
}
