import SwiftMultiplatformHttp

/// Server info: GET {server}/identity.
struct PlexSystemOperations: Sendable {
    let api: PlexApiClient

    func getIdentity() async throws -> PlexResponse<IdentityContainer> {
        try await api.fetchContainer(HttpUrl("\(try api.requireBaseUrl())/identity"))
    }

    /// GET {server}/: the server's name (`PlexServerRoot.friendlyName`). Unlike /identity this
    /// usually needs a token, unless the server allows its local network without sign-in.
    func getServerRoot() async throws -> PlexResponse<PlexServerRoot> {
        try await api.fetchContainer(HttpUrl("\(try api.requireBaseUrl())/"))
    }
}

/// Sign-in via plex.tv PIN codes.
struct PlexAuthenticationOperations: Sendable {
    let api: PlexApiClient

    /// A short (4 character) code, for the user to type at plex.tv/link. (strong=true makes a long
    /// one meant for app.plex.tv/auth links instead, which plex.tv/link doesn't take.)
    func createPin() async throws -> PlexResponse<PlexPin> {
        try await api.send(HttpUrl("\(PLEX_TV_BASE)/api/v2/pins"))
    }

    func getPin(id: Int64) async throws -> PlexResponse<PlexPin> {
        try await api.fetch(HttpUrl("\(PLEX_TV_BASE)/api/v2/pins/\(id)"))
    }
}

/// What the account can reach (plex.tv): its servers, with addresses and tokens.
struct PlexResourcesOperations: Sendable {
    let api: PlexApiClient

    /// GET plex.tv/api/v2/resources: every resource on the account; filter with
    /// `PlexResource.isServer`.
    func getResources() async throws -> PlexResponse<[PlexResource]> {
        try await api.fetch(
            HttpUrl("\(PLEX_TV_BASE)/api/v2/resources")
                .addQueryParameter("includeHttps", "1")
                .addQueryParameter("includeRelay", "1")
        )
    }
}

/// The plex.tv account.
struct PlexUserOperations: Sendable {
    let api: PlexApiClient

    /// Who the token belongs to: GET plex.tv/api/v2/user.
    func getAccount() async throws -> PlexResponse<PlexAccount> {
        try await api.fetch(HttpUrl("\(PLEX_TV_BASE)/api/v2/user"))
    }
}

/// Libraries and their items, on the Plex Media Server.
struct PlexLibraryOperations: Sendable {
    /// Plex's "is not" filter on a title's content rating; its values are OR'd (comma-separated).
    private static let ratingFilter = "contentRating!"

    /// The same on an episode's show.
    private static let showRatingFilter = "show.contentRating!"

    /// Items read at a time by `getAllSectionItems`.
    private static let sectionPageSize = 500

    let api: PlexApiClient

    func getSections() async throws -> PlexResponse<[PlexDirectory]> {
        let sections: PlexResponse<SectionsContainer> = try await api.fetchContainer(
            url("/library/sections")
        )
        return sections.map { $0.directory }
    }

    /// `excludedRatings`: leave out titles with these content ratings (unrated ones stay).
    func getSectionItems(sectionKey: String, start: Int, size: Int, excludedRatings: [String] = [])
        async throws -> PlexResponse<[PlexMetadata]>
    {
        try await getSectionPage(
            sectionKey: sectionKey,
            start: start,
            size: size,
            excludedRatings: excludedRatings,
        )
        .map { $0.metadata }
    }

    /// Everything in the section, read page by page; any page failing fails it all (see
    /// `readAllPages`).
    func getAllSectionItems(sectionKey: String, excludedRatings: [String] = []) async throws
        -> [PlexMetadata]
    {
        try await readAllPages(pageSize: Self.sectionPageSize) { start in
            try await getSectionPage(
                sectionKey: sectionKey,
                start: start,
                size: Self.sectionPageSize,
                excludedRatings: excludedRatings,
            )
            .content
        }
    }

    private func getSectionPage(
        sectionKey: String,
        start: Int,
        size: Int,
        excludedRatings: [String],
    ) async throws -> PlexResponse<MetadataContainer> {
        try await api.fetchContainer(
            excludeRatings(
                try url("/library/sections/\(HttpUrl.escape(sectionKey))/all")
                    .addQueryParameter("includeGuids", "1"),
                filter: Self.ratingFilter,
                ratings: excludedRatings,
            )
            .addQueryParameter("X-Plex-Container-Start", String(start))
            .addQueryParameter("X-Plex-Container-Size", String(size))
        )
    }

    /// `count` of the section's items at random; `type` narrows it (4: a show section's episodes).
    /// `excludedRatings`: leave out titles with these content ratings (an episode by its show's).
    func getRandomSectionItems(
        sectionKey: String,
        count: Int,
        type: Int? = nil,
        excludedRatings: [String] = [],
    ) async throws -> PlexResponse<[PlexMetadata]> {
        try await metadata(
            excludeRatings(
                try url("/library/sections/\(HttpUrl.escape(sectionKey))/all")
                    .addQueryParameter("includeGuids", "1")
                    .addQueryParameter("sort", "random")
                    .addQueryParameter("type", type.map(String.init)),
                filter: type == nil ? Self.ratingFilter : Self.showRatingFilter,
                ratings: excludedRatings,
            )
            .addQueryParameter("X-Plex-Container-Start", "0")
            .addQueryParameter("X-Plex-Container-Size", String(count))
        )
    }

    func getMetadata(ratingKey: String) async throws -> PlexResponse<PlexMetadata?> {
        try await metadata(
            try url("/library/metadata/\(HttpUrl.escape(ratingKey))")
                .addQueryParameter("includeGuids", "1")
                .addQueryParameter("includeChapters", "1")
        )
        .map { $0.first }
    }

    /// Items like this one ("More like this").
    func getSimilar(ratingKey: String, count: Int) async throws -> PlexResponse<[PlexMetadata]> {
        try await metadata(
            try url("/library/metadata/\(HttpUrl.escape(ratingKey))/similar")
                .addQueryParameter("includeGuids", "1")
                .addQueryParameter("count", String(count))
        )
    }

    /// Every episode of a show (`showKey`), season by season.
    func getAllEpisodes(showKey: String) async throws -> PlexResponse<[PlexMetadata]> {
        try await metadata(
            try url("/library/metadata/\(HttpUrl.escape(showKey))/allLeaves")
                .addQueryParameter("includeGuids", "1")
        )
    }

    /// Its extras: trailers, featurettes, deleted scenes… (see PlexMetadata.extraType).
    func getExtras(ratingKey: String) async throws -> PlexResponse<[PlexMetadata]> {
        try await metadata(try url("/library/metadata/\(HttpUrl.escape(ratingKey))/extras"))
    }

    /// Where playback is (`state`: "playing", "paused" or "stopped"; `timeMs` of `durationMs`):
    /// Plex keeps the resume point from these, and marks it watched near the end.
    @discardableResult
    func reportTimeline(ratingKey: String, state: String, timeMs: Int64, durationMs: Int64?)
        async throws -> PlexResponse<String>
    {
        try await api.fetchText(
            try url("/:/timeline")
                .addQueryParameter("ratingKey", ratingKey)
                .addQueryParameter("key", "/library/metadata/\(ratingKey)")
                .addQueryParameter("state", state)
                .addQueryParameter("time", String(timeMs))
                .addQueryParameter("duration", durationMs.map(String.init))
        )
    }

    /// Ends the server stream made with `session=``session` (see transcodeUrl), and the work it was
    /// doing.
    @discardableResult
    func stopTranscode(session: String) async throws -> PlexResponse<String> {
        try await api.fetchText(
            try url("/video/:/transcode/universal/stop")
                .addQueryParameter("session", session)
        )
    }

    /// Marks it watched (`watched`) or unwatched.
    @discardableResult
    func setWatched(ratingKey: String, watched: Bool) async throws -> PlexResponse<String> {
        try await api.fetchText(
            try url("/:/\(watched ? "scrobble" : "unscrobble")")
                .addQueryParameter("key", ratingKey)
                .addQueryParameter("identifier", "com.plexapp.plugins.library")
        )
    }

    /// What the signed-in user is part-way through, and next episodes (Plex's "On Deck").
    func getOnDeck(size: Int) async throws -> PlexResponse<[PlexMetadata]> {
        try await metadata(
            try url("/library/onDeck")
                .addQueryParameter("includeGuids", "1")
                .addQueryParameter("X-Plex-Container-Start", "0")
                .addQueryParameter("X-Plex-Container-Size", String(size))
        )
    }

    /// The newest items across the server's libraries.
    func getRecentlyAdded(size: Int) async throws -> PlexResponse<[PlexMetadata]> {
        try await metadata(
            try url("/library/recentlyAdded")
                .addQueryParameter("includeGuids", "1")
                .addQueryParameter("X-Plex-Container-Start", "0")
                .addQueryParameter("X-Plex-Container-Size", String(size))
        )
    }

    private func url(_ path: String) throws -> HttpUrl {
        HttpUrl(try api.requireBaseUrl() + path)
    }

    private func metadata(_ url: HttpUrl) async throws -> PlexResponse<[PlexMetadata]> {
        let container: PlexResponse<MetadataContainer> = try await api.fetchContainer(url)
        return container.map { $0.metadata }
    }

    /// Adds Plex's filter leaving out `ratings` (nothing when there are none).
    private func excludeRatings(_ url: HttpUrl, filter: String, ratings: [String]) -> HttpUrl {
        url.addQueryParameter(filter, ratings.isEmpty ? nil : ratings.joined(separator: ","))
    }
}

/// Global search, flattened from Plex hubs.
struct PlexSearchOperations: Sendable {
    let api: PlexApiClient

    func search(query: String, limit: Int) async throws -> PlexResponse<[PlexMetadata]> {
        let hubs: PlexResponse<HubContainer> = try await api.fetchContainer(
            HttpUrl("\(try api.requireBaseUrl())/hubs/search")
                .addQueryParameter("query", query)
                .addQueryParameter("limit", String(limit))
        )
        return hubs.map { container in container.hub.flatMap { $0.metadata } }
    }
}
