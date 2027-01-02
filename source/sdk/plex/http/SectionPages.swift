/// Every item of a list read a page of `pageSize` at a time: `loadPage` reads the one starting at an
/// index. All or nothing: a page that fails, or ends before the list does, fails the whole read (a
/// shortened list would be saved as the library).
func readAllPages(pageSize: Int, loadPage: (_ start: Int) async throws -> MetadataContainer)
    async throws -> [PlexMetadata]
{
    var items: [PlexMetadata] = []
    var more = true
    repeat {
        let page = try await loadPage(items.count)
        items += page.metadata
        let total = page.totalSize
        more = total.map { items.count < $0 } ?? (page.metadata.count == pageSize)
        if more && page.metadata.isEmpty {
            throw PlexException(
                message: "Plex stopped at \(items.count) of \(total.map(String.init) ?? "?") items"
            )
        }
    } while more
    // A library that changed between two pages can send a title twice.
    var seen = Set<String>()
    return items.filter { seen.insert($0.ratingKey).inserted }
}
