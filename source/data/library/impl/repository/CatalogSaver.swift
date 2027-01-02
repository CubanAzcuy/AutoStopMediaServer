import CoreStorageApi
import SdkApi

/// Saves the owner's whole movie and show lists, as `owner`'s library: Common Sense looks them up,
/// and sub accounts read their ages and lengths from it. Only the owner's loads are saved (a sub
/// account sees a filtered list).
struct CatalogSaver: Sendable {
    let catalog: any CatalogStore
    let owner: LibraryOwner

    func save(type: LibraryType, titles: [MediaItem]) async throws {
        try await catalog.saveLibrary(
            owner: owner,
            kind: type.catalogKind,
            items: titles.map { toCatalogItem($0, type: type) },
        )
    }

    private func toCatalogItem(_ title: MediaItem, type: LibraryType) -> CatalogItem {
        CatalogItem(
            itemId: title.id,
            kind: type.catalogKind,
            title: title.name,
            sortName: title.sortName,
            year: title.year,
            overview: title.overview,
            genres: title.genres,
            officialRating: title.officialRating,
            posterUrl: title.artwork.poster,
            runtimeMs: title.runtime?.wholeMilliseconds,
        )
    }
}

extension LibraryType {
    /// What titles of this type are saved as.
    var catalogKind: CatalogKind {
        switch self {
            case .movies: .movie
            case .shows: .show
        }
    }
}

extension Duration {
    var wholeMilliseconds: Int64 {
        components.seconds * 1000 + components.attoseconds / 1_000_000_000_000_000
    }
}
