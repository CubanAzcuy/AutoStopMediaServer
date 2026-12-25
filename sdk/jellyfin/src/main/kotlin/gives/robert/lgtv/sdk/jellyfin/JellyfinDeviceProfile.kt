package gives.robert.lgtv.sdk.jellyfin

import android.content.Context
import android.hardware.display.DisplayManager
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaFormat
import android.os.Build
import android.view.Display
import org.jellyfin.sdk.model.api.CodecProfile
import org.jellyfin.sdk.model.api.CodecType
import org.jellyfin.sdk.model.api.DeviceProfile
import org.jellyfin.sdk.model.api.DlnaProfileType
import org.jellyfin.sdk.model.api.EncodingContext
import org.jellyfin.sdk.model.api.MediaStreamProtocol
import org.jellyfin.sdk.model.api.ProfileCondition
import org.jellyfin.sdk.model.api.ProfileConditionType
import org.jellyfin.sdk.model.api.ProfileConditionValue
import org.jellyfin.sdk.model.api.SubtitleDeliveryMethod
import org.jellyfin.sdk.model.api.VideoRangeType
import org.jellyfin.sdk.model.deviceprofile.buildDeviceProfile
import android.media.MediaCodecInfo.CodecProfileLevel as Level

/** What ExoPlayer reads as a file. */
private val DIRECT_PLAY_CONTAINERS = arrayOf("mkv", "webm", "mp4", "m4v", "mov", "ts", "mpegts", "m2ts")

/** 120 Mbps: enough for 4K remuxes on the local network. */
private const val MAX_BITRATE = 120_000_000

/** Uncompressed sound, which ExoPlayer plays with no decoder. */
private val PCM_CODECS = listOf("pcm_s16le", "pcm_s24le", "pcm_s32le", "pcm_s16be", "pcm_s24be", "pcm_f32le")

/** Video that's only direct played with a hardware decoder: in software it stutters on a TV box. */
private val HARDWARE_ONLY_CODECS = setOf("hevc", "av1", "vp9")

private const val DOLBY_VISION_MIME = "video/dolby-vision"

/** The output types that are the HDMI cable to a TV or receiver. */
private val HDMI_OUTPUTS = buildSet {
    add(AudioDeviceInfo.TYPE_HDMI)
    add(AudioDeviceInfo.TYPE_HDMI_ARC)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) add(AudioDeviceInfo.TYPE_HDMI_EARC)
}

/**
 * A software (CPU) decoder. Android 10+ says so; before that (the SHIELD is on 9), Android's own
 * software decoders are named "OMX.google.…" / "c2.android.…".
 */
private val MediaCodecInfo.isSoftware: Boolean
    get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) isSoftwareOnly
    else name.startsWith("OMX.google.", ignoreCase = true) || name.startsWith("c2.android.", ignoreCase = true)

/**
 * What this box can play, as a Jellyfin device profile: Jellyfin compares each file against it
 * and says whether it can be played as it is (direct play), only repackaged (direct stream), or
 * must be transcoded, and gives the transcode's URL.
 *
 * - Direct play: the containers ExoPlayer reads, with the video codecs this box decodes and the
 *   audio it decodes or passes through to the TV / receiver over HDMI (DTS, TrueHD…), and PCM.
 *   HEVC, AV1 and VP9 only with a hardware decoder.
 * - Video range: only the HDR kinds the screen shows (and what falls back to one of them).
 * - Codec limits: per video codec, the hardware decoder's size, profiles and level, so a file
 *   beyond them (4K on a 1080p box, 10-bit on an 8-bit decoder) isn't sent as it is. No bitrate
 *   limit per codec (decoders report it unreliably); [MAX_BITRATE] caps the whole stream.
 * - Transcoding: HLS in MPEG-TS, to HEVC if this box decodes it (keeps HDR), else H.264. Not
 *   fragmented MP4: Jellyfin's fMP4 segments can start at a negative time (the AAC encoder's
 *   lead-in), which ExoPlayer refuses ("Top bit not zero").
 * - Subtitles: text as separate files or in the HLS manifest, image ones (PGS) in the video.
 */
internal fun deviceProfile(appContext: Context): DeviceProfile {
    val decoders = boxDecoders
    val video = decoders.video.keys.toTypedArray()
    val audio = (decoders.audio + PCM_CODECS + hdmiPassthrough(appContext)).toTypedArray()
    val hdrTypes = displayHdrTypes(appContext)
    val ranges = videoRanges(hdrTypes, dolbyVision = decoders.dolbyVision && Display.HdrCapabilities.HDR_TYPE_DOLBY_VISION in hdrTypes)
    return buildDeviceProfile {
        name = "Hour Glass TV"
        maxStreamingBitrate = MAX_BITRATE
        maxStaticBitrate = MAX_BITRATE

        directPlayProfile {
            type = DlnaProfileType.VIDEO
            container(*DIRECT_PLAY_CONTAINERS)
            videoCodec(*video)
            audioCodec(*audio)
        }

        transcodingProfile {
            type = DlnaProfileType.VIDEO
            context = EncodingContext.STREAMING
            protocol = MediaStreamProtocol.HLS
            container = "ts"
            videoCodec(*listOfNotNull("hevc".takeIf { it in decoders.video }, "h264").toTypedArray())
            audioCodec(*listOf("eac3", "ac3", "aac").filter { it in audio || it == "aac" }.toTypedArray())
            maxAudioChannels = "6"
        }

        decoders.video.forEach { (codec, best) -> add(codecProfile(codec, best, ranges)) }

        // Text subtitles: as their own file, or in the HLS manifest when transcoding.
        listOf("srt", "subrip", "vtt", "webvtt", "ass", "ssa").forEach { format ->
            subtitleProfile(format, SubtitleDeliveryMethod.EXTERNAL)
            subtitleProfile(format, SubtitleDeliveryMethod.EMBED)
        }
        subtitleProfile("vtt", SubtitleDeliveryMethod.HLS)
        // Image subtitles stay in the video; ExoPlayer draws PGS and DVD subtitles itself.
        listOf("pgssub", "dvdsub", "dvbsub").forEach { subtitleProfile(it, SubtitleDeliveryMethod.EMBED) }
    }
}

/** The HDR kinds ([Display.HdrCapabilities] types) the screen shows now: none on an SDR one. */
private fun displayHdrTypes(context: Context): Set<Int> {
    val display = context.getSystemService(DisplayManager::class.java)?.getDisplay(Display.DEFAULT_DISPLAY) ?: return emptySet()
    val types = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
        display.mode.supportedHdrTypes
    } else {
        @Suppress("DEPRECATION")
        display.hdrCapabilities?.supportedHdrTypes
    }
    return types?.toSet().orEmpty()
}

/**
 * The video ranges to direct play on a screen showing [hdrTypes]. [dolbyVision]: the screen and a
 * decoder both do it; without that, Dolby Vision files with a base layer the screen shows still
 * play as that (ExoPlayer decodes the base layer), and the ones without one don't.
 */
internal fun videoRanges(hdrTypes: Set<Int>, dolbyVision: Boolean): List<VideoRangeType> = buildList {
    val hdr10 = Display.HdrCapabilities.HDR_TYPE_HDR10 in hdrTypes
    val hlg = Display.HdrCapabilities.HDR_TYPE_HLG in hdrTypes
    val hdr10Plus = Display.HdrCapabilities.HDR_TYPE_HDR10_PLUS in hdrTypes
    add(VideoRangeType.SDR)
    add(VideoRangeType.DOVI_WITH_SDR)
    if (hdr10) add(VideoRangeType.HDR10)
    if (hlg) add(VideoRangeType.HLG)
    if (hdr10Plus) add(VideoRangeType.HDR10_PLUS)
    if (hdr10 || dolbyVision) add(VideoRangeType.DOVI_WITH_HDR10)
    if (hlg || dolbyVision) add(VideoRangeType.DOVI_WITH_HLG)
    if (hdr10Plus || dolbyVision) add(VideoRangeType.DOVI_WITH_HDR10_PLUS)
    if (dolbyVision) {
        add(VideoRangeType.DOVI)
        add(VideoRangeType.DOVI_WITH_EL)
        add(VideoRangeType.DOVI_WITH_ELHDR10_PLUS)
    }
}

/**
 * This box's decoders: per Jellyfin video codec, the most capable one; the audio codecs it
 * decodes; whether it has a Dolby Vision one.
 */
private class Decoders(
    val video: Map<String, MediaCodecInfo.CodecCapabilities>,
    val audio: Set<String>,
    val dolbyVision: Boolean,
)

/** Read once: the box's decoders don't change while the app runs. */
private val boxDecoders: Decoders by lazy { decoders() }

private fun decoders(): Decoders {
    val video = mutableMapOf<String, Pair<MediaCodecInfo.CodecCapabilities, MediaCodecInfo>>()
    val audio = mutableSetOf<String>()
    var dolbyVision = false
    for (info in MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos) {
        if (info.isEncoder) continue
        for (mime in info.supportedTypes) {
            jellyfinAudioCodec(mime)?.let { audio += it }
            if (mime.equals(DOLBY_VISION_MIME, ignoreCase = true)) dolbyVision = true
            val codec = jellyfinVideoCodec(mime) ?: continue
            if (codec in HARDWARE_ONLY_CODECS && info.isSoftware) continue
            val capabilities = info.getCapabilitiesForType(mime)
            // Several decoders per codec (hardware, software): keep the one that goes biggest,
            // preferring hardware; software 4K decoding can't keep up on a TV box.
            val current = video[codec]
            if (current == null || capabilities.isBetterThan(current.first, info, current.second)) video[codec] = capabilities to info
        }
    }
    return Decoders(video.mapValues { it.value.first }, audio, dolbyVision)
}

/**
 * Hardware beats software (a software decoder can't keep up with 4K on a TV box, and often
 * supports fewer profiles: the SHIELD's software HEVC decoder has no Main 10, so no HDR); then
 * the bigger supported height wins.
 */
private fun MediaCodecInfo.CodecCapabilities.isBetterThan(
    other: MediaCodecInfo.CodecCapabilities,
    info: MediaCodecInfo,
    otherInfo: MediaCodecInfo,
): Boolean {
    if (info.isSoftware != otherInfo.isSoftware) return !info.isSoftware
    val height = videoCapabilities?.supportedHeights?.upper ?: 0
    val otherHeight = other.videoCapabilities?.supportedHeights?.upper ?: 0
    return height > otherHeight
}

/**
 * The surround formats the HDMI output takes as they are (the TV or receiver decodes them),
 * so ExoPlayer can pass them through instead of the server converting them. None while the
 * sound goes elsewhere (Bluetooth or wired headphones, a USB headset): those only take decoded
 * sound, so a DTS track would play silent.
 */
private fun hdmiPassthrough(context: Context): Set<String> {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return emptySet()
    val audio = context.getSystemService(AudioManager::class.java) ?: return emptySet()
    val outputs = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
    if (outputs.any { it.type in SOUND_TAKES_PRIORITY_OVER_HDMI }) return emptySet()
    val encodings = outputs
        .filter { it.type in HDMI_OUTPUTS }
        .flatMap { it.encodings.toList() }
        .toSet()
    return buildSet {
        if (AudioFormat.ENCODING_AC3 in encodings) add("ac3")
        if (AudioFormat.ENCODING_E_AC3 in encodings) add("eac3")
        if (AudioFormat.ENCODING_DTS in encodings || AudioFormat.ENCODING_DTS_HD in encodings) add("dts")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && AudioFormat.ENCODING_DOLBY_TRUEHD in encodings) add("truehd")
    }
}

/** Outputs that take the sound from HDMI when connected (Android routes media to them). */
private val SOUND_TAKES_PRIORITY_OVER_HDMI = buildSet {
    add(AudioDeviceInfo.TYPE_BLUETOOTH_A2DP)
    add(AudioDeviceInfo.TYPE_WIRED_HEADPHONES)
    add(AudioDeviceInfo.TYPE_WIRED_HEADSET)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) add(AudioDeviceInfo.TYPE_USB_HEADSET)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        add(AudioDeviceInfo.TYPE_BLE_HEADSET)
        add(AudioDeviceInfo.TYPE_BLE_SPEAKER)
    }
}

/** The limits for [codec]: the decoder's size, profiles and highest level; the screen's video [ranges]. */
private fun codecProfile(codec: String, capabilities: MediaCodecInfo.CodecCapabilities, ranges: List<VideoRangeType>): CodecProfile {
    val mime = capabilities.mimeType
    val conditions = buildList {
        capabilities.videoCapabilities?.let { addAll(size(it)) }
        addAll(profilesAndLevel(capabilities.profileLevels.orEmpty().toList(), mime))
        val allowedRanges = ranges.joinToString("|") { it.serialName }
        add(ProfileCondition(ProfileConditionType.EQUALS_ANY, ProfileConditionValue.VIDEO_RANGE_TYPE, allowedRanges, isRequired = false))
    }
    return CodecProfile(type = CodecType.VIDEO, codec = codec, conditions = conditions, applyConditions = emptyList())
}

private fun size(video: MediaCodecInfo.VideoCapabilities): List<ProfileCondition> = listOf(
    atMost(ProfileConditionValue.WIDTH, video.supportedWidths.upper),
    atMost(ProfileConditionValue.HEIGHT, video.supportedHeights.upper),
)

private fun profilesAndLevel(levels: List<MediaCodecInfo.CodecProfileLevel>, mime: String): List<ProfileCondition> = buildList {
    val profiles = levels.mapNotNull { jellyfinProfile(mime, it.profile) }.flatMap { withConstrained(it) }.distinct()
    if (profiles.isNotEmpty()) {
        // Jellyfin takes the allowed values pipe-separated.
        add(ProfileCondition(ProfileConditionType.EQUALS_ANY, ProfileConditionValue.VIDEO_PROFILE, profiles.joinToString("|"), isRequired = false))
    }
    // Android's level constants grow with the level, so the largest is the highest supported.
    levels.maxOfOrNull { it.level }?.let { jellyfinLevel(mime, it) }?.let { add(atMost(ProfileConditionValue.VIDEO_LEVEL, it)) }
}

/** A box that decodes baseline or high decodes the constrained kind of it, which Jellyfin names apart. */
private fun withConstrained(profile: String): List<String> = when (profile) {
    "baseline", "high" -> listOf(profile, "constrained $profile")
    else -> listOf(profile)
}

private fun atMost(property: ProfileConditionValue, value: Int) =
    ProfileCondition(ProfileConditionType.LESS_THAN_EQUAL, property, value.toString(), isRequired = false)

private fun jellyfinVideoCodec(mime: String): String? = when (mime) {
    MediaFormat.MIMETYPE_VIDEO_AVC -> "h264"
    MediaFormat.MIMETYPE_VIDEO_HEVC -> "hevc"
    MediaFormat.MIMETYPE_VIDEO_AV1 -> "av1"
    MediaFormat.MIMETYPE_VIDEO_VP9 -> "vp9"
    MediaFormat.MIMETYPE_VIDEO_MPEG2 -> "mpeg2video"
    MediaFormat.MIMETYPE_VIDEO_MPEG4 -> "mpeg4"
    "video/wvc1", "video/vc1" -> "vc1"
    else -> null
}

private fun jellyfinAudioCodec(mime: String): String? = when (mime) {
    MediaFormat.MIMETYPE_AUDIO_AAC -> "aac"
    MediaFormat.MIMETYPE_AUDIO_MPEG -> "mp3"
    "audio/mpeg-L2" -> "mp2"
    MediaFormat.MIMETYPE_AUDIO_AC3 -> "ac3"
    MediaFormat.MIMETYPE_AUDIO_EAC3 -> "eac3"
    MediaFormat.MIMETYPE_AUDIO_FLAC -> "flac"
    MediaFormat.MIMETYPE_AUDIO_OPUS -> "opus"
    MediaFormat.MIMETYPE_AUDIO_VORBIS -> "vorbis"
    "audio/true-hd" -> "truehd"
    "audio/vnd.dts", "audio/vnd.dts.hd" -> "dts"
    else -> null
}

/** Jellyfin's name for an Android codec profile. */
private fun jellyfinProfile(mime: String, profile: Int): String? = when (mime) {
    MediaFormat.MIMETYPE_VIDEO_AVC -> when (profile) {
        Level.AVCProfileBaseline, Level.AVCProfileConstrainedBaseline -> "baseline"
        Level.AVCProfileMain -> "main"
        Level.AVCProfileExtended -> "extended"
        Level.AVCProfileHigh, Level.AVCProfileConstrainedHigh -> "high"
        Level.AVCProfileHigh10 -> "high 10"
        Level.AVCProfileHigh422 -> "high 4:2:2"
        Level.AVCProfileHigh444 -> "high 4:4:4"
        else -> null
    }
    MediaFormat.MIMETYPE_VIDEO_HEVC -> when (profile) {
        Level.HEVCProfileMain -> "main"
        Level.HEVCProfileMain10, Level.HEVCProfileMain10HDR10, Level.HEVCProfileMain10HDR10Plus -> "main 10"
        Level.HEVCProfileMainStill -> "main still picture"
        else -> null
    }
    MediaFormat.MIMETYPE_VIDEO_AV1 -> when (profile) {
        Level.AV1ProfileMain8, Level.AV1ProfileMain10, Level.AV1ProfileMain10HDR10, Level.AV1ProfileMain10HDR10Plus -> "main"
        else -> null
    }
    MediaFormat.MIMETYPE_VIDEO_VP9 -> when (profile) {
        Level.VP9Profile0 -> "profile 0"
        Level.VP9Profile1 -> "profile 1"
        Level.VP9Profile2, Level.VP9Profile2HDR, Level.VP9Profile2HDR10Plus -> "profile 2"
        Level.VP9Profile3, Level.VP9Profile3HDR, Level.VP9Profile3HDR10Plus -> "profile 3"
        else -> null
    }
    else -> null
}

/** Jellyfin's number for an Android codec level: H.264 "4.1" is 41, HEVC level × 30 (5.1 is 153). */
private fun jellyfinLevel(mime: String, level: Int): Int? = when (mime) {
    MediaFormat.MIMETYPE_VIDEO_AVC -> when (level) {
        Level.AVCLevel1 -> 10
        Level.AVCLevel1b, Level.AVCLevel11 -> 11
        Level.AVCLevel12 -> 12
        Level.AVCLevel13 -> 13
        Level.AVCLevel2 -> 20
        Level.AVCLevel21 -> 21
        Level.AVCLevel22 -> 22
        Level.AVCLevel3 -> 30
        Level.AVCLevel31 -> 31
        Level.AVCLevel32 -> 32
        Level.AVCLevel4 -> 40
        Level.AVCLevel41 -> 41
        Level.AVCLevel42 -> 42
        Level.AVCLevel5 -> 50
        Level.AVCLevel51 -> 51
        Level.AVCLevel52 -> 52
        Level.AVCLevel6 -> 60
        Level.AVCLevel61 -> 61
        Level.AVCLevel62 -> 62
        else -> null
    }
    MediaFormat.MIMETYPE_VIDEO_HEVC -> when (level) {
        Level.HEVCMainTierLevel1, Level.HEVCHighTierLevel1 -> 30
        Level.HEVCMainTierLevel2, Level.HEVCHighTierLevel2 -> 60
        Level.HEVCMainTierLevel21, Level.HEVCHighTierLevel21 -> 63
        Level.HEVCMainTierLevel3, Level.HEVCHighTierLevel3 -> 90
        Level.HEVCMainTierLevel31, Level.HEVCHighTierLevel31 -> 93
        Level.HEVCMainTierLevel4, Level.HEVCHighTierLevel4 -> 120
        Level.HEVCMainTierLevel41, Level.HEVCHighTierLevel41 -> 123
        Level.HEVCMainTierLevel5, Level.HEVCHighTierLevel5 -> 150
        Level.HEVCMainTierLevel51, Level.HEVCHighTierLevel51 -> 153
        Level.HEVCMainTierLevel52, Level.HEVCHighTierLevel52 -> 156
        Level.HEVCMainTierLevel6, Level.HEVCHighTierLevel6 -> 180
        Level.HEVCMainTierLevel61, Level.HEVCHighTierLevel61 -> 183
        Level.HEVCMainTierLevel62, Level.HEVCHighTierLevel62 -> 186
        else -> null
    }
    else -> null
}
