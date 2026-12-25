package gives.robert.lgtv.ui.playback

import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.SpatialAudio
import gives.robert.lgtv.sdk.api.library.SubtitleTrack
import java.util.Locale

/**
 * ISO 639-2/B, the "bibliographic" codes files often carry ("fre", "ger"): [Locale] only names the
 * other forms, so each maps to its ISO 639-1 code.
 */
private val BibliographicCodes = mapOf(
    "alb" to "sq", "arm" to "hy", "baq" to "eu", "bur" to "my", "chi" to "zh",
    "cze" to "cs", "dut" to "nl", "fre" to "fr", "geo" to "ka", "ger" to "de",
    "gre" to "el", "ice" to "is", "mac" to "mk", "mao" to "mi", "may" to "ms",
    "per" to "fa", "rum" to "ro", "slo" to "sk", "tib" to "bo", "wel" to "cy",
)

/**
 * The [PlaybackChoices] for a title, for a presenter to put in its state: every version, and the
 * picked [version]'s audio tracks and subtitles (plus "Off"), with [versionId] / [audioId] /
 * [subtitleId] marked (null subtitle = off). Version is left out with no versions, Audio with no audio tracks.
 */
fun playbackChoicesOf(
    versions: List<MediaVersion>,
    versionId: String?,
    audioId: String?,
    subtitleId: String?,
): PlaybackChoices = buildMap {
    val version = versions.firstOrNull { it.id == versionId }
    if (versions.isNotEmpty()) {
        put(PlaybackSetting.Version, PlaybackChoice(versions.map { it.option() }, versionId))
    }
    val audio = version?.audio.orEmpty()
    if (audio.isNotEmpty()) {
        put(PlaybackSetting.Audio, PlaybackChoice(audio.mapIndexed { i, track -> track.option(i) }, audioId))
    }
    if (version != null) {
        val off = PlaybackOption(null, "Off")
        put(PlaybackSetting.Subtitles, PlaybackChoice(listOf(off) + version.subtitles.mapIndexed { i, track -> track.option(i) }, subtitleId))
    }
}

// Each option's [PlaybackOption.detail] only adds what its [PlaybackOption.short] doesn't say.

/** Short "4K Dolby Vision P8 (HEVC)", detail "MKV · 62 Mbps" (and the server's name, if different). */
private fun MediaVersion.option() = PlaybackOption(
    id = id,
    label = name,
    detail = listOfNotNull(
        name.takeIf { it != video?.describe() },
        container?.uppercase(),
        bitrateBps?.takeIf { it > 0 }?.let { "${(it + 500_000) / 1_000_000} Mbps" },
    ).joinToString(" · ").ifEmpty { null },
    short = video?.let { stream -> stream.describe() + (stream.codec?.let { codec -> " (${videoCodecName(codec)})" } ?: "") } ?: name,
)

/** Short "English (TrueHD 7.1 Atmos)", detail "Commentary · Default". */
private fun AudioTrack.option(index: Int) = PlaybackOption(
    id = id,
    label = languageName(language) ?: title ?: "Track ${index + 1}",
    short = (languageName(language) ?: title ?: "Track ${index + 1}") + listOfNotNull(
        codec?.let(::shortAudioCodecName),
        layout?.let(::layoutName) ?: channels?.let(::channelsName),
        when (spatial) {
            SpatialAudio.DOLBY_ATMOS -> "Atmos"
            SpatialAudio.DTS_X -> "DTS:X"
            null -> null
        },
    ).joinToString(" ").let { if (it.isEmpty()) "" else " ($it)" },
    detail = listOfNotNull(
        title?.takeIf { it.isNotBlank() && languageName(language) != null && !it.looksLikeServerSummary() },
        "Default".takeIf { isDefault },
    ).joinToString(" · ").ifEmpty { null },
)

/** Short "English Forced (PGS)", detail "SDH · External". */
private fun SubtitleTrack.option(index: Int) = PlaybackOption(
    id = id,
    label = languageName(language) ?: title ?: "Subtitles ${index + 1}",
    short = (languageName(language) ?: title ?: "Subtitles ${index + 1}") +
        (if (isForced) " Forced" else "") +
        (codec?.let { " (${subtitleCodecName(it)})" } ?: ""),
    detail = listOfNotNull(
        title?.takeIf { it.isNotBlank() && languageName(language) != null && !it.looksLikeServerSummary() },
        "External".takeIf { isExternal },
    ).joinToString(" · ").ifEmpty { null },
)

/**
 * A language's name in the device's language, from an ISO 639 code ("eng" → "English"). Null for
 * no code, "und" (undetermined), or one the system doesn't know.
 */
fun languageName(code: String?): String? {
    if (code.isNullOrBlank() || code.equals("und", ignoreCase = true)) return null
    val tag = BibliographicCodes[code.lowercase(Locale.ROOT)] ?: code
    val name = Locale.forLanguageTag(tag).getDisplayLanguage(Locale.getDefault())
    return name.takeIf { it.isNotBlank() && !it.equals(tag, ignoreCase = true) }
        ?.replaceFirstChar { it.titlecase(Locale.getDefault()) }
}

/** Jellyfin's made-up titles ("English - Dolby TrueHD 7.1 - Default") repeat what the detail already says. */
private fun String.looksLikeServerSummary(): Boolean = contains(" - ")

private fun videoCodecName(codec: String): String = when (codec.lowercase()) {
    "hevc", "h265" -> "HEVC"
    "h264", "avc" -> "H.264"
    "av1" -> "AV1"
    "vp9" -> "VP9"
    "mpeg2video" -> "MPEG-2"
    "vc1" -> "VC-1"
    else -> codec.uppercase()
}

private fun audioCodecName(codec: String): String = when (codec.lowercase()) {
    "truehd" -> "Dolby TrueHD"
    "eac3" -> "Dolby Digital+"
    "ac3" -> "Dolby Digital"
    "dts", "dca" -> "DTS"
    "dts-hd ma", "dtshd", "dts-hd" -> "DTS-HD MA"
    "aac" -> "AAC"
    "flac" -> "FLAC"
    "opus" -> "Opus"
    "mp3" -> "MP3"
    "pcm", "lpcm" -> "PCM"
    else -> if (codec.startsWith("pcm", ignoreCase = true)) "PCM" else codec.uppercase()
}

/** The chip form: "TrueHD", "DD+", "DTS-HD MA"… */
private fun shortAudioCodecName(codec: String): String = when (codec.lowercase()) {
    "truehd" -> "TrueHD"
    "eac3" -> "DD+"
    "ac3" -> "DD"
    else -> audioCodecName(codec)
}

private fun subtitleCodecName(codec: String): String = when (codec.lowercase()) {
    "subrip", "srt" -> "SRT"
    "ass", "ssa" -> "ASS"
    "pgssub", "pgs", "hdmv_pgs_subtitle" -> "PGS"
    "dvdsub", "dvd_subtitle", "vobsub" -> "VobSub"
    "webvtt", "vtt" -> "WebVTT"
    "mov_text", "tx3g" -> "Text"
    else -> codec.uppercase()
}

/** "5.1(side)" → "5.1", "stereo" → "Stereo". */
private fun layoutName(layout: String): String = layout.substringBefore('(').trim().replaceFirstChar { it.titlecase(Locale.ROOT) }

private fun channelsName(channels: Int): String? = when (channels) {
    1 -> "Mono"
    2 -> "Stereo"
    6 -> "5.1"
    8 -> "7.1"
    else -> "$channels ch".takeIf { channels > 0 }
}
