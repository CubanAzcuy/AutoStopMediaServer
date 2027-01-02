import CoreBasics
import DataLibraryApi
import SafeDI
import SwiftMultiplatformHttp

/// Between the app's Trakt types and the JSON ones.
extension TraktClient {
    func toTokens(_ response: TokenResponse) -> TraktTokens {
        TraktTokens(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken,
            expiresInSeconds: response.expiresIn,
        )
    }

    private func toJson(_ ids: TraktIds) -> IdsJson {
        IdsJson(tmdb: ids.tmdb, imdb: ids.imdb, tvdb: ids.tvdb)
    }

    func toIds(_ json: IdsJson) -> TraktIds {
        TraktIds(tmdb: json.tmdb, imdb: json.imdb, tvdb: json.tvdb)
    }

    func toScrobbleBody(_ media: TraktMedia, progress: Double) -> ScrobbleBody {
        switch media {
            case .movie(let ids):
                ScrobbleBody(movie: RefJson(ids: toJson(ids)), progress: progress)
            case .episode(let show, let season, let number):
                ScrobbleBody(
                    show: RefJson(ids: toJson(show)),
                    episode: EpisodeNumberJson(season: season, number: number),
                    progress: progress,
                )
        }
    }

    /// Movies as they come; episodes by show, then season.
    func toHistoryBody(_ media: [TraktMedia]) -> HistoryBody {
        var movies: [RefJson] = []
        var shows: [TraktIds] = []
        var seasons: [TraktIds: [Int]] = [:]
        var episodes: [TraktIds: [Int: [Int]]] = [:]
        for item in media {
            switch item {
                case .movie(let ids):
                    movies.append(RefJson(ids: toJson(ids)))
                case .episode(let show, let season, let number):
                    if seasons[show] == nil { shows.append(show) }
                    if episodes[show]?[season] == nil { seasons[show, default: []].append(season) }
                    episodes[show, default: [:]][season, default: []].append(number)
            }
        }
        let showRefs = shows.map { show in
            ShowRefJson(
                ids: toJson(show),
                seasons: (seasons[show] ?? [])
                    .map { season in
                        SeasonRefJson(
                            number: season,
                            episodes: (episodes[show]?[season] ?? [])
                                .map { EpisodeRefJson(number: $0) },
                        )
                    },
            )
        }
        return HistoryBody(movies: movies, shows: showRefs)
    }
}
