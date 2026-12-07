package gives.robert.lgtv.data.library.impl.watching

import gives.robert.lgtv.trakt.api.TraktSync
import gives.robert.lgtv.sdk.api.contentOrNull
import gives.robert.lgtv.sdk.api.library.ExternalIds
import gives.robert.lgtv.sdk.api.library.ItemType
import gives.robert.lgtv.sdk.api.library.LibraryApi
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.sdk.api.library.PlaybackEvent
import gives.robert.lgtv.sdk.api.library.PlaybackReport
import gives.robert.lgtv.storage.api.AccountKey
import gives.robert.lgtv.trakt.api.ScrobbleAction
import gives.robert.lgtv.trakt.api.TraktIds
import gives.robert.lgtv.trakt.api.TraktMedia
import java.util.concurrent.ConcurrentHashMap

/**
 * Trakt, for [account] (nothing happens unless it's linked):
 * - [adjust]: a title Trakt says was watched shows as watched (whatever the server says);
 * - [report]: playing scrobbles (start, pause, stop), only when that changes;
 * - [setPlayed]: marking watched or not goes to Trakt's history too.
 * Trakt knows titles by their TMDB / IMDb / TVDB ids; an episode by its show's and its numbers,
 * so a show's ids are looked up once ([server]) and kept.
 */
internal class TraktStep(
    private val trakt: TraktSync,
    private val account: AccountKey,
    private val server: LibraryApi,
) {
    /** A show's ids by its id (none: the server has no match). */
    private val showIds = ConcurrentHashMap<String, TraktIds>()

    /** What a played title is on Trakt, by its id (a report only says the id). */
    private val playing = ConcurrentHashMap<String, TraktMedia>()

    /** The last scrobble sent per title, so progress ticks don't repeat it. */
    private val lastAction = ConcurrentHashMap<String, ScrobbleAction>()

    suspend fun adjust(titles: List<MediaItem>): List<MediaItem> {
        if (titles.none { title -> title.type == ItemType.MOVIE || title.type == ItemType.EPISODE }) return titles
        val watched = trakt.watched(account)
        if (watched.isEmpty) return titles
        return titles.map { title ->
            val media = mediaOf(title)
            if (media != null && !title.userData.played && watched.has(media)) title.copy(userData = title.userData.copy(played = true)) else title
        }
    }

    suspend fun report(report: PlaybackReport) {
        if (!trakt.isLinked(account)) return
        val action = when {
            report.event == PlaybackEvent.STOPPED -> ScrobbleAction.STOP
            report.paused -> ScrobbleAction.PAUSE
            else -> ScrobbleAction.START
        }
        if (report.event == PlaybackEvent.PROGRESS && lastAction[report.itemId] == action) return
        lastAction[report.itemId] = action
        if (action == ScrobbleAction.STOP) lastAction.remove(report.itemId)
        val media = playing[report.itemId] ?: server.details(report.itemId).contentOrNull()?.let { title -> mediaOf(title) } ?: return
        playing[report.itemId] = media
        val length = report.duration?.inWholeMilliseconds?.takeIf { it > 0 } ?: return
        val percent = (report.position.inWholeMilliseconds * 100.0 / length).coerceIn(0.0, 100.0)
        trakt.scrobble(account, action, media, percent)
    }

    suspend fun setPlayed(itemId: String, played: Boolean) {
        if (!trakt.isLinked(account)) return
        val media = server.details(itemId).contentOrNull()?.let { title -> mediaOf(title) } ?: return
        trakt.setWatched(account, media, played)
    }

    /** [title] as Trakt knows it; null when the server has no ids for it (or its show). */
    private suspend fun mediaOf(title: MediaItem): TraktMedia? = when (title.type) {
        ItemType.MOVIE -> title.externalIds.toTrakt().takeIf { ids -> !ids.isEmpty }?.let(TraktMedia::Movie)
        ItemType.EPISODE -> {
            val season = title.seasonNumber
            val number = title.episodeNumber
            val show = title.seriesId?.let { seriesId -> showIdsOf(seriesId) }
            if (season == null || number == null || show == null || show.isEmpty) null else TraktMedia.Episode(show, season, number)
        }
        else -> null
    }

    private suspend fun showIdsOf(seriesId: String): TraktIds =
        showIds[seriesId] ?: (server.details(seriesId).contentOrNull()?.externalIds?.toTrakt() ?: TraktIds()).also { ids -> showIds[seriesId] = ids }

    private fun ExternalIds.toTrakt() = TraktIds(tmdb = tmdb, imdb = imdb, tvdb = tvdb)
}
