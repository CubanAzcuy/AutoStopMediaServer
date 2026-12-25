package gives.robert.lgtv.sdk.plex.http

/**
 * Every item of a list read a page of [pageSize] at a time: [loadPage] reads the one starting at an
 * index. All or nothing: a page that fails, or ends before the list does, fails the whole read (a
 * shortened list would be saved as the library).
 */
internal suspend fun readAllPages(pageSize: Int, loadPage: suspend (start: Int) -> MetadataContainer): List<PlexMetadata> {
    val items = mutableListOf<PlexMetadata>()
    do {
        val page = loadPage(items.size)
        items += page.metadata
        val total = page.totalSize
        val more = if (total != null) items.size < total else page.metadata.size == pageSize
        if (more && page.metadata.isEmpty()) throw PlexException("Plex stopped at ${items.size} of $total items")
    } while (more)
    // A library that changed between two pages can send a title twice.
    return items.distinctBy { item -> item.ratingKey }
}
