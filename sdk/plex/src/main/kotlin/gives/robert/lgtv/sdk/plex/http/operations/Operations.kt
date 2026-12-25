package gives.robert.lgtv.sdk.plex.http.operations

import gives.robert.lgtv.sdk.plex.http.HubContainer
import gives.robert.lgtv.sdk.plex.http.IdentityContainer
import gives.robert.lgtv.sdk.plex.http.MetadataContainer
import gives.robert.lgtv.sdk.plex.http.PLEX_TV_BASE
import gives.robert.lgtv.sdk.plex.http.PlexAccount
import gives.robert.lgtv.sdk.plex.http.PlexApiClient
import gives.robert.lgtv.sdk.plex.http.PlexDirectory
import gives.robert.lgtv.sdk.plex.http.PlexMetadata
import gives.robert.lgtv.sdk.plex.http.PlexPin
import gives.robert.lgtv.sdk.plex.http.PlexResource
import gives.robert.lgtv.sdk.plex.http.PlexServerRoot
import gives.robert.lgtv.sdk.plex.http.Response
import gives.robert.lgtv.sdk.plex.http.SectionsContainer
import gives.robert.lgtv.sdk.plex.http.fetch
import gives.robert.lgtv.sdk.plex.http.fetchContainer
import gives.robert.lgtv.sdk.plex.http.map
import gives.robert.lgtv.sdk.plex.http.readAllPages
import gives.robert.lgtv.sdk.plex.http.send
import io.ktor.client.request.parameter

/** Server info: GET {server}/identity. */
class SystemApi internal constructor(private val api: PlexApiClient) {
    suspend fun getIdentity(): Response<IdentityContainer> =
        api.fetchContainer("${api.requireBaseUrl()}/identity")

    /**
     * GET {server}/: the server's name ([PlexServerRoot.friendlyName]). Unlike /identity this
     * usually needs a token, unless the server allows its local network without sign-in.
     */
    suspend fun getServerRoot(): Response<PlexServerRoot> =
        api.fetchContainer("${api.requireBaseUrl()}/")
}

/** Sign-in via plex.tv PIN codes. */
class AuthenticationApi internal constructor(private val api: PlexApiClient) {
    /**
     * A short (4 character) code, for the user to type at plex.tv/link. (strong=true makes a long
     * one meant for app.plex.tv/auth links instead, which plex.tv/link doesn't take.)
     */
    suspend fun createPin(): Response<PlexPin> =
        api.send("$PLEX_TV_BASE/api/v2/pins")

    suspend fun getPin(id: Long): Response<PlexPin> =
        api.fetch("$PLEX_TV_BASE/api/v2/pins/$id")
}

/** What the account can reach (plex.tv): its servers, with addresses and tokens. */
class ResourcesApi internal constructor(private val api: PlexApiClient) {
    /** GET plex.tv/api/v2/resources: every resource on the account; filter with [PlexResource.isServer]. */
    suspend fun getResources(): Response<List<PlexResource>> =
        api.fetch("$PLEX_TV_BASE/api/v2/resources") {
            parameter("includeHttps", 1)
            parameter("includeRelay", 1)
        }
}

/** The plex.tv account. */
class UserApi internal constructor(private val api: PlexApiClient) {
    /** Who the token belongs to: GET plex.tv/api/v2/user. */
    suspend fun getAccount(): Response<PlexAccount> =
        api.fetch("$PLEX_TV_BASE/api/v2/user")
}

/** Libraries and their items, on the Plex Media Server. */
class LibraryApi internal constructor(private val api: PlexApiClient) {
    private companion object {
        /** Plex's "is not" filter on a title's content rating; its values are OR'd (comma-separated). */
        const val RATING_FILTER = "contentRating!"

        /** The same on an episode's show. */
        const val SHOW_RATING_FILTER = "show.contentRating!"

        /** Items read at a time by [getAllSectionItems]. */
        const val SECTION_PAGE_SIZE = 500
    }

    /** Adds Plex's filter leaving out [ratings] (nothing when there are none). */
    private fun io.ktor.client.request.HttpRequestBuilder.excludeRatings(filter: String, ratings: List<String>) {
        if (ratings.isNotEmpty()) parameter(filter, ratings.joinToString(","))
    }

    suspend fun getSections(): Response<List<PlexDirectory>> =
        api.fetchContainer<SectionsContainer>("${api.requireBaseUrl()}/library/sections")
            .map { it.directory }

    /** [excludedRatings]: leave out titles with these content ratings (unrated ones stay). */
    suspend fun getSectionItems(sectionKey: String, start: Int, size: Int, excludedRatings: List<String> = emptyList()): Response<List<PlexMetadata>> =
        getSectionPage(sectionKey, start, size, excludedRatings).map { it.metadata }

    /** Everything in the section, read page by page; any page failing fails it all (see [readAllPages]). */
    suspend fun getAllSectionItems(sectionKey: String, excludedRatings: List<String> = emptyList()): List<PlexMetadata> =
        readAllPages(SECTION_PAGE_SIZE) { start -> getSectionPage(sectionKey, start, SECTION_PAGE_SIZE, excludedRatings).content }

    private suspend fun getSectionPage(sectionKey: String, start: Int, size: Int, excludedRatings: List<String>): Response<MetadataContainer> =
        api.fetchContainer("${api.requireBaseUrl()}/library/sections/$sectionKey/all") {
            parameter("includeGuids", 1)
            excludeRatings(RATING_FILTER, excludedRatings)
            parameter("X-Plex-Container-Start", start)
            parameter("X-Plex-Container-Size", size)
        }

    /**
     * [count] of the section's items at random; [type] narrows it (4: a show section's episodes).
     * [excludedRatings]: leave out titles with these content ratings (an episode by its show's).
     */
    suspend fun getRandomSectionItems(sectionKey: String, count: Int, type: Int? = null, excludedRatings: List<String> = emptyList()): Response<List<PlexMetadata>> =
        api.fetchContainer<MetadataContainer>("${api.requireBaseUrl()}/library/sections/$sectionKey/all") {
            parameter("includeGuids", 1)
            parameter("sort", "random")
            type?.let { parameter("type", it) }
            excludeRatings(if (type == null) RATING_FILTER else SHOW_RATING_FILTER, excludedRatings)
            parameter("X-Plex-Container-Start", 0)
            parameter("X-Plex-Container-Size", count)
        }.map { it.metadata }

    suspend fun getMetadata(ratingKey: String): Response<PlexMetadata?> =
        api.fetchContainer<MetadataContainer>("${api.requireBaseUrl()}/library/metadata/$ratingKey") {
            parameter("includeGuids", 1)
            parameter("includeChapters", 1)
        }.map { it.metadata.firstOrNull() }

    /** Items like this one ("More like this"). */
    suspend fun getSimilar(ratingKey: String, count: Int): Response<List<PlexMetadata>> =
        api.fetchContainer<MetadataContainer>("${api.requireBaseUrl()}/library/metadata/$ratingKey/similar") {
            parameter("includeGuids", 1)
            parameter("count", count)
        }.map { it.metadata }

    /** Every episode of a show ([showKey]), season by season. */
    suspend fun getAllEpisodes(showKey: String): Response<List<PlexMetadata>> =
        api.fetchContainer<MetadataContainer>("${api.requireBaseUrl()}/library/metadata/$showKey/allLeaves") {
            parameter("includeGuids", 1)
        }
            .map { it.metadata }

    /** Its extras: trailers, featurettes, deleted scenes… (see PlexMetadata.extraType). */
    suspend fun getExtras(ratingKey: String): Response<List<PlexMetadata>> =
        api.fetchContainer<MetadataContainer>("${api.requireBaseUrl()}/library/metadata/$ratingKey/extras")
            .map { it.metadata }

    /**
     * Where playback is ([state]: "playing", "paused" or "stopped"; [timeMs] of [durationMs]):
     * Plex keeps the resume point from these, and marks it watched near the end.
     */
    suspend fun reportTimeline(ratingKey: String, state: String, timeMs: Long, durationMs: Long?): Response<String> =
        api.fetch<String>("${api.requireBaseUrl()}/:/timeline") {
            parameter("ratingKey", ratingKey)
            parameter("key", "/library/metadata/$ratingKey")
            parameter("state", state)
            parameter("time", timeMs)
            durationMs?.let { parameter("duration", it) }
        }

    /** Ends the server stream made with `session=`[session] (see transcodeUrl), and the work it was doing. */
    suspend fun stopTranscode(session: String): Response<String> =
        api.fetch<String>("${api.requireBaseUrl()}/video/:/transcode/universal/stop") {
            parameter("session", session)
        }

    /** Marks it watched ([watched]) or unwatched. */
    suspend fun setWatched(ratingKey: String, watched: Boolean): Response<String> =
        api.fetch<String>("${api.requireBaseUrl()}/:/${if (watched) "scrobble" else "unscrobble"}") {
            parameter("key", ratingKey)
            parameter("identifier", "com.plexapp.plugins.library")
        }

    /** What the signed-in user is part-way through, and next episodes (Plex's "On Deck"). */
    suspend fun getOnDeck(size: Int): Response<List<PlexMetadata>> =
        api.fetchContainer<MetadataContainer>("${api.requireBaseUrl()}/library/onDeck") {
            parameter("includeGuids", 1)
            parameter("X-Plex-Container-Start", 0)
            parameter("X-Plex-Container-Size", size)
        }.map { it.metadata }

    /** The newest items across the server's libraries. */
    suspend fun getRecentlyAdded(size: Int): Response<List<PlexMetadata>> =
        api.fetchContainer<MetadataContainer>("${api.requireBaseUrl()}/library/recentlyAdded") {
            parameter("includeGuids", 1)
            parameter("X-Plex-Container-Start", 0)
            parameter("X-Plex-Container-Size", size)
        }.map { it.metadata }
}

/** Global search, flattened from Plex hubs. */
class SearchApi internal constructor(private val api: PlexApiClient) {
    suspend fun search(query: String, limit: Int): Response<List<PlexMetadata>> =
        api.fetchContainer<HubContainer>("${api.requireBaseUrl()}/hubs/search") {
            parameter("query", query)
            parameter("limit", limit)
        }.map { container -> container.hub.flatMap { it.metadata } }
}
