import CoreStorageApi
import GRDB
import GRDBSq
import SafeDI

/// A saved item's columns, as its queries read them.
struct ItemColumns {
    let itemId: String
    let kind: String
    let title: String
    let sortName: String
    let year: Int64?
    let overview: String?
    let genres: String
    let officialRating: String?
    let posterUrl: String?
    let runtimeMs: Int64?

    var item: CatalogItem {
        CatalogItem(
            itemId: itemId,
            kind: kind == "show" ? .show : .movie,
            title: title,
            sortName: sortName,
            year: year.map { Int($0) },
            overview: overview,
            genres: genres.split(separator: SqlCatalogStore.genreSeparator).map(String.init),
            officialRating: officialRating,
            posterUrl: posterUrl,
            runtimeMs: runtimeMs,
        )
    }
}
