package gives.robert.lgtv.sdk.api.library

/**
 * The title's ids in the public databases, as the server matched it: what other services (Trakt)
 * know it by. Null when the server has no match. For an episode they're the episode's own; its
 * show's come with the show.
 */
data class ExternalIds(
    val tmdb: Int? = null,
    /** "tt0133093". */
    val imdb: String? = null,
    val tvdb: Int? = null,
) {
    val isEmpty: Boolean get() = tmdb == null && imdb == null && tvdb == null

    companion object {
        val None = ExternalIds()

        /** From "tmdb://603", "imdb://tt0133093", "tvdb://81189" style ids (Plex's guids); others are skipped. */
        fun fromGuids(guids: List<String>): ExternalIds {
            fun valueOf(scheme: String) = guids.firstOrNull { guid -> guid.startsWith("$scheme://") }?.substringAfter("://")?.takeIf { it.isNotBlank() }
            return ExternalIds(tmdb = valueOf("tmdb")?.toIntOrNull(), imdb = valueOf("imdb"), tvdb = valueOf("tvdb")?.toIntOrNull())
        }

        /** From a "Tmdb" / "Imdb" / "Tvdb" map, any case (Jellyfin's provider ids). */
        fun fromProviders(providers: Map<String, String?>): ExternalIds {
            fun valueOf(name: String) = providers.entries.firstOrNull { (key, _) -> key.equals(name, ignoreCase = true) }?.value?.takeIf { it.isNotBlank() }
            return ExternalIds(tmdb = valueOf("Tmdb")?.toIntOrNull(), imdb = valueOf("Imdb"), tvdb = valueOf("Tvdb")?.toIntOrNull())
        }
    }
}
