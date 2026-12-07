package gives.robert.lgtv.trakt.api

/** A title's ids, as Trakt matches them: any one is enough. */
data class TraktIds(val tmdb: Int? = null, val imdb: String? = null, val tvdb: Int? = null) {
    val isEmpty: Boolean get() = tmdb == null && imdb == null && tvdb == null

    /** Lookup keys, one per id it has ("tmdb:603"). */
    val keys: List<String> get() = listOfNotNull(tmdb?.let { "tmdb:$it" }, imdb?.let { "imdb:$it" }, tvdb?.let { "tvdb:$it" })
}

/** Something to track: a movie, or one episode of a show (by the show's ids and its numbers). */
sealed interface TraktMedia {
    data class Movie(val ids: TraktIds) : TraktMedia
    data class Episode(val show: TraktIds, val season: Int, val number: Int) : TraktMedia
}

enum class ScrobbleAction(val path: String) { START("start"), PAUSE("pause"), STOP("stop") }

/** What a Trakt user has watched, for looking titles up by any of their ids. */
class TraktWatched private constructor(
    private val movieKeys: Set<String>,
    private val episodeKeys: Set<String>,
) {
    constructor(movies: List<TraktIds>, episodes: List<TraktMedia.Episode>) :
        this(movies.flatMap { ids -> ids.keys }.toSet(), episodes.flatMap(::keysOf).toSet())

    val isEmpty: Boolean get() = movieKeys.isEmpty() && episodeKeys.isEmpty()

    fun has(media: TraktMedia): Boolean = when (media) {
        is TraktMedia.Movie -> media.ids.keys.any { key -> key in movieKeys }
        is TraktMedia.Episode -> keysOf(media).any { key -> key in episodeKeys }
    }

    /** A copy with [media] marked watched (or not), without asking Trakt again. */
    fun with(media: TraktMedia, watched: Boolean): TraktWatched = when (media) {
        is TraktMedia.Movie -> TraktWatched(movieKeys.changed(media.ids.keys, watched), episodeKeys)
        is TraktMedia.Episode -> TraktWatched(movieKeys, episodeKeys.changed(keysOf(media), watched))
    }

    private fun Set<String>.changed(keys: List<String>, add: Boolean): Set<String> = if (add) this + keys else this - keys.toSet()

    companion object {
        val Nothing = TraktWatched(emptySet(), emptySet())

        /** An episode's keys: one per show id, with its numbers ("tmdb:1399/1/3"). */
        private fun keysOf(episode: TraktMedia.Episode): List<String> =
            episode.show.keys.map { show -> "$show/${episode.season}/${episode.number}" }
    }
}
