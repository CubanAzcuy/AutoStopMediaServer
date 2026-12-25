package gives.robert.lgtv.sdk.plex.http

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class IdentityContainer(
    val version: String? = null,
    val machineIdentifier: String? = null,
)

@Serializable
data class SectionsContainer(
    @SerialName("Directory") val directory: List<PlexDirectory> = emptyList(),
)

@Serializable
data class PlexDirectory(
    val key: String = "",
    val title: String = "",
    val type: String = "",
)

@Serializable
data class MetadataContainer(
    @SerialName("Metadata") val metadata: List<PlexMetadata> = emptyList(),
    /** How many there are in all, when only a page of them was asked for. */
    val totalSize: Int? = null,
)

@Serializable
data class HubContainer(
    @SerialName("Hub") val hub: List<PlexHub> = emptyList(),
)

@Serializable
data class PlexHub(
    @SerialName("Metadata") val metadata: List<PlexMetadata> = emptyList(),
)

@Serializable
data class PlexMetadata(
    /** Its id; a row without one is skipped. */
    val ratingKey: String = "",
    val title: String = "",
    /** Four colours from the artwork's corners (newer servers), as "rrggbb". */
    @SerialName("UltraBlurColors") val ultraBlurColors: PlexUltraBlurColors? = null,
    /** The title to sort by ("Matrix, The" style handled by Plex; missing: sort by [title]). */
    val titleSort: String? = null,
    val year: Int? = null,
    val type: String? = null,
    /** An episode's number in its season. */
    val index: Int? = null,
    /** An episode's season number (0 = specials). */
    val parentIndex: Int? = null,
    /** The poster (an episode's still, for an episode). Paths like "/library/metadata/1/thumb/…". */
    val thumb: String? = null,
    /** The wide background picture (Plex's backdrop). */
    val art: String? = null,
    val banner: String? = null,
    /** An episode's show (its ratingKey). */
    val grandparentRatingKey: String? = null,
    /** An episode's show: its poster and background. */
    val grandparentThumb: String? = null,
    val grandparentArt: String? = null,
    /** The newer typed list: "coverPoster", "background", "snapshot", "clearLogo". */
    @SerialName("Image") val images: List<PlexImage> = emptyList(),
    /** The synopsis. */
    val summary: String? = null,
    val originalTitle: String? = null,
    val tagline: String? = null,
    /** The age rating ("PG-13", "TV-MA"). */
    val contentRating: String? = null,
    /** Critics' score, 0–10 (e.g. Rotten Tomatoes / 10). */
    val rating: Float? = null,
    /** Audience score, 0–10. */
    val audienceRating: Float? = null,
    @SerialName("Genre") val genres: List<PlexTag> = emptyList(),
    @SerialName("Media") val media: List<PlexMedia> = emptyList(),
    /** Length in milliseconds. */
    val duration: Long? = null,
    /** Where the user stopped, in milliseconds; absent if not started. */
    val viewOffset: Long? = null,
    /** Times watched; 0 or absent = unwatched. */
    val viewCount: Int? = null,
    @SerialName("Role") val roles: List<PlexPerson> = emptyList(),
    @SerialName("Director") val directors: List<PlexPerson> = emptyList(),
    @SerialName("Writer") val writers: List<PlexPerson> = emptyList(),
    @SerialName("Producer") val producers: List<PlexPerson> = emptyList(),
    /** Only with includeChapters=1 (the single-item call). */
    @SerialName("Chapter") val chapters: List<PlexChapter> = emptyList(),
    /** Its ids elsewhere ("tmdb://603", "imdb://tt0133093"); only with includeGuids=1. */
    @SerialName("Guid") val guids: List<PlexGuid> = emptyList(),
    /**
     * Set on an extra: 1 trailer, 2 deleted scene, 3 interview, 5 behind the scenes, 6 scene,
     * 10 featurette, 11 short.
     */
    val extraType: Int? = null,
)

/** Cast or crew: [tag] is the name, [role] the character (actors only). */
@Serializable
data class PlexPerson(
    val id: Long? = null,
    val tag: String = "",
    val role: String? = null,
    val thumb: String? = null,
)

/** A chapter: times in milliseconds. */
@Serializable
data class PlexChapter(
    val tag: String? = null,
    val startTimeOffset: Long = 0,
    val thumb: String? = null,
)

@Serializable
data class PlexImage(val type: String = "", val url: String = "")

/** A named tag on an item (a genre, label, …). */
@Serializable
data class PlexTag(val tag: String = "")

@Serializable
data class PlexMedia(
    val id: Long = 0,
    val videoResolution: String? = null,
    val bitrate: Long? = null,
    val container: String? = null,
    val width: Int? = null,
    val height: Int? = null,
    @SerialName("Part") val part: List<PlexPart> = emptyList(),
)

/** One file of a [PlexMedia]. [key]: its path on the server, to stream it as it is ("/library/parts/…/file.mkv"). */
@Serializable
data class PlexPart(
    val key: String? = null,
    @SerialName("Stream") val stream: List<PlexStream> = emptyList(),
)

/**
 * streamType: 1 = video, 2 = audio, 3 = subtitle. [id] picks the track for playback.
 * Dolby Vision: [doviPresent] with its profile / level, and [doviBlCompatId] says the base layer
 * (1 / 6 = HDR10, 2 = SDR, 4 = HLG, 0 = none). [colorTrc]: "smpte2084" = PQ (HDR10), "arib-std-b67" = HLG.
 */
@Serializable
data class PlexStream(
    val id: Long = 0,
    val streamType: Int = 0,
    val codec: String? = null,
    val displayTitle: String? = null,
    val extendedDisplayTitle: String? = null,
    val title: String? = null,
    /** The language's name ("English"); [languageCode] is the ISO 639-2 code ("eng"). */
    val language: String? = null,
    val languageCode: String? = null,
    val width: Int? = null,
    val height: Int? = null,
    val channels: Int? = null,
    val audioChannelLayout: String? = null,
    @Serializable(with = PlexBooleanSerializer::class) val default: Boolean = false,
    @Serializable(with = PlexBooleanSerializer::class) val forced: Boolean = false,
    /** Set on a subtitle that's a separate file (its download path). */
    val key: String? = null,
    val colorTrc: String? = null,
    @SerialName("DOVIPresent") @Serializable(with = PlexBooleanSerializer::class) val doviPresent: Boolean = false,
    @SerialName("DOVIProfile") val doviProfile: Int? = null,
    @SerialName("DOVILevel") val doviLevel: Int? = null,
    @SerialName("DOVIBLCompatID") val doviBlCompatId: Int? = null,
    @SerialName("DOVIELPresent") @Serializable(with = PlexBooleanSerializer::class) val doviElPresent: Boolean = false,
)

@Serializable
data class PlexPin(
    val id: Long,
    val code: String = "",
    val authToken: String? = null,
)

/** The plex.tv account a token belongs to. */
@Serializable
data class PlexAccount(
    val id: Long,
    val username: String? = null,
    val title: String? = null,
    /** Avatar: a full https URL on plex.tv, no token needed. */
    val thumb: String? = null,
)

/**
 * Something on the plex.tv account (a server, a player, …). Servers have "server" in [provides].
 * [accessToken] is the token for this server: the account's own for owned servers, a separate one
 * for servers shared with the account.
 */
@Serializable
data class PlexResource(
    val name: String = "",
    val clientIdentifier: String = "",
    val provides: String? = null,
    @Serializable(with = PlexBooleanSerializer::class) val owned: Boolean = false,
    val accessToken: String? = null,
    val productVersion: String? = null,
    val connections: List<PlexConnection>? = null,
) {
    val isServer: Boolean get() = "server" in provides.orEmpty().split(',')
}

/**
 * One way to reach a resource. [uri] is the address to use (often an https `*.plex.direct` name);
 * [address] and [port] are the raw IP and port. [local] = same network; [relay] = through Plex's
 * relay (slow, capped).
 */
@Serializable
data class PlexConnection(
    val protocol: String = "http",
    val address: String = "",
    val port: Int = 32400,
    val uri: String = "",
    @Serializable(with = PlexBooleanSerializer::class) val local: Boolean = false,
    @Serializable(with = PlexBooleanSerializer::class) val relay: Boolean = false,
)

/** The server's root container: its display name. */
@Serializable
data class PlexServerRoot(
    val friendlyName: String? = null,
    val version: String? = null,
)

/** The artwork's colour at each corner, "rrggbb" (Plex's UltraBlur, for backgrounds). */
@Serializable
data class PlexUltraBlurColors(
    val topLeft: String? = null,
    val topRight: String? = null,
    val bottomLeft: String? = null,
    val bottomRight: String? = null,
)


/** One of an item's outside ids, e.g. "tmdb://603". */
@Serializable
data class PlexGuid(val id: String = "")
