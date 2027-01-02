/// The title's ids in the public databases, as the server matched it: what other services (Trakt)
/// know it by. Nil when the server has no match. For an episode they're the episode's own; its
/// show's come with the show.
public struct ExternalIds: Hashable, Sendable {
    public var tmdb: Int?
    /// "tt0133093".
    public var imdb: String?
    public var tvdb: Int?

    public init(tmdb: Int? = nil, imdb: String? = nil, tvdb: Int? = nil) {
        self.tmdb = tmdb
        self.imdb = imdb
        self.tvdb = tvdb
    }

    public var isEmpty: Bool { tmdb == nil && imdb == nil && tvdb == nil }

    public static let none = ExternalIds()

    /// From "tmdb://603", "imdb://tt0133093", "tvdb://81189" style ids (Plex's guids); others are
    /// skipped.
    public static func fromGuids(_ guids: [String]) -> ExternalIds {
        ExternalIds(
            tmdb: value(of: "tmdb", in: guids).flatMap { Int($0) },
            imdb: value(of: "imdb", in: guids),
            tvdb: value(of: "tvdb", in: guids).flatMap { Int($0) },
        )
    }

    /// From a "Tmdb" / "Imdb" / "Tvdb" map, any case (Jellyfin's provider ids).
    public static func fromProviders(_ providers: [String: String?]) -> ExternalIds {
        ExternalIds(
            tmdb: value(named: "Tmdb", in: providers).flatMap { Int($0) },
            imdb: value(named: "Imdb", in: providers),
            tvdb: value(named: "Tvdb", in: providers).flatMap { Int($0) },
        )
    }

    private static func value(of scheme: String, in guids: [String]) -> String? {
        let prefix = "\(scheme)://"
        guard let guid = guids.first(where: { $0.hasPrefix(prefix) }) else { return nil }
        return nonBlank(String(guid.dropFirst(prefix.count)))
    }

    private static func value(named name: String, in providers: [String: String?]) -> String? {
        providers.first { key, _ in key.lowercased() == name.lowercased() }?.value.flatMap(nonBlank)
    }

    private static func nonBlank(_ text: String) -> String? { text.trimmed.isEmpty ? nil : text }
}
