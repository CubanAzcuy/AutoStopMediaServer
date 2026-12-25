package gives.robert.lgtv.data.library.impl.repository

import gives.robert.lgtv.sdk.api.library.LibraryType
import gives.robert.lgtv.sdk.api.library.MediaItem
import gives.robert.lgtv.storage.api.CatalogItem
import gives.robert.lgtv.storage.api.CatalogKind
import gives.robert.lgtv.storage.api.CatalogStore
import gives.robert.lgtv.storage.api.LibraryOwner

/**
 * Saves the owner's whole movie and show lists, as [owner]'s library: Common Sense looks them up,
 * and sub accounts read their ages and lengths from it. Only the owner's loads are saved (a sub
 * account sees a filtered list).
 */
internal class CatalogSaver(
    private val catalog: CatalogStore,
    private val owner: LibraryOwner,
) {
    suspend fun save(type: LibraryType, titles: List<MediaItem>) {
        catalog.saveLibrary(owner, type.catalogKind(), titles.map { title -> title.toCatalogItem(type) })
    }

    private fun MediaItem.toCatalogItem(type: LibraryType) = CatalogItem(
        itemId = id,
        kind = type.catalogKind(),
        title = name,
        sortName = sortName,
        year = year,
        overview = overview,
        genres = genres,
        officialRating = officialRating,
        posterUrl = artwork.poster,
        runtimeMs = runtime?.inWholeMilliseconds,
    )
}

/** What titles of this type are saved as. */
internal fun LibraryType.catalogKind(): CatalogKind = when (this) {
    LibraryType.MOVIES -> CatalogKind.MOVIE
    LibraryType.SHOWS -> CatalogKind.SHOW
}
