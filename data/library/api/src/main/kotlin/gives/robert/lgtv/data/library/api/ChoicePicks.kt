package gives.robert.lgtv.data.library.api

import gives.robert.lgtv.sdk.api.library.AudioTrack
import gives.robert.lgtv.sdk.api.library.MediaVersion
import gives.robert.lgtv.sdk.api.library.SubtitleTrack

/** What to play a title with: the version and its audio and subtitle tracks (null subtitles: off). */
data class Picks(val versionId: String?, val audioId: String?, val subtitleId: String?)

/** The server's default audio (or the first). */
fun MediaVersion.defaultAudio(): AudioTrack? = audio.firstOrNull { it.isDefault } ?: audio.firstOrNull()

/** The server's default subtitles (or forced ones), else off. */
fun MediaVersion.defaultSubtitle(): SubtitleTrack? = subtitles.firstOrNull { it.isDefault } ?: subtitles.firstOrNull { it.isForced }

/**
 * The picks for [versions] from the account's last [ItemChoice] (null: the server's defaults).
 * The version by id (else the first); audio by id, else the same language, else the default;
 * subtitles likewise, and off when they were last turned off.
 */
fun ItemChoice?.picksFor(versions: List<MediaVersion>): Picks {
    val version = versions.firstOrNull { it.id == this?.versionId } ?: versions.firstOrNull()
        ?: return Picks(null, null, null)
    if (this == null) return Picks(version.id, version.defaultAudio()?.id, version.defaultSubtitle()?.id)
    val audio = version.audio.firstOrNull { it.id == audioId }
        ?: audioLanguage?.let { language -> version.audio.firstOrNull { it.language == language } }
        ?: version.defaultAudio()
    val subtitle = when {
        subtitleId == null && subtitleLanguage == null -> null
        else -> version.subtitles.firstOrNull { it.id == subtitleId }
            ?: subtitleLanguage?.let { language -> version.subtitles.firstOrNull { it.language == language } }
    }
    return Picks(version.id, audio?.id, subtitle?.id)
}

/** The choice to remember for these picks: the ids, and the tracks' languages (for another version). */
fun choiceOf(versions: List<MediaVersion>, versionId: String?, audioId: String?, subtitleId: String?): ItemChoice {
    val version = versions.firstOrNull { it.id == versionId } ?: versions.firstOrNull()
    return ItemChoice(
        versionId = version?.id,
        audioId = audioId,
        audioLanguage = version?.audio?.firstOrNull { it.id == audioId }?.language,
        subtitleId = subtitleId,
        subtitleLanguage = version?.subtitles?.firstOrNull { it.id == subtitleId }?.language,
    )
}
