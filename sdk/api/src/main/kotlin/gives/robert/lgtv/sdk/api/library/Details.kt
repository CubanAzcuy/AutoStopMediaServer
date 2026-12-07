package gives.robert.lgtv.sdk.api.library

import kotlin.time.Duration

/**
 * The signed-in user's state for an item. [resumePosition]: where they stopped part-way through,
 * null if they haven't started (or finished it).
 */
data class UserData(
    val played: Boolean = false,
    val isFavorite: Boolean = false,
    val resumePosition: Duration? = null,
) {
    companion object {
        val None = UserData()
    }
}

/** Someone in the cast or crew. [role]: the character for an actor ("Ellen Ripley"), or null. */
data class Person(
    val id: String,
    val name: String,
    val kind: PersonKind,
    val role: String? = null,
    val imageUrl: String? = null,
)

enum class PersonKind { ACTOR, DIRECTOR, WRITER, PRODUCER, OTHER }

/** A chapter in the video: where it starts, its name, and a still from it. */
data class Chapter(
    val start: Duration,
    val name: String? = null,
    val imageUrl: String? = null,
)

/**
 * A trailer hosted elsewhere (usually YouTube): a link to open, not a file on the server. Trailers
 * that are files on the server come as [Extra]s of kind [ExtraKind.TRAILER].
 */
data class RemoteTrailer(val url: String, val name: String? = null)

/** A bonus video on the server for an item: a trailer, featurette, deleted scene… */
data class Extra(
    val id: String,
    val name: String,
    val kind: ExtraKind,
    val runtime: Duration? = null,
    val artwork: Artwork = Artwork.None,
)

enum class ExtraKind { TRAILER, BEHIND_THE_SCENES, FEATURETTE, DELETED_SCENE, INTERVIEW, SCENE, SHORT, CLIP, OTHER }
