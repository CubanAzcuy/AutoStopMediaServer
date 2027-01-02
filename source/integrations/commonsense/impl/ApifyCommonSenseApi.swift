import CoreStorageApi
import IntegrationsCommonSenseApi
import SwiftMultiplatformHttp

/// Startup (about 40 s) and margin, plus about 7 s a title (seen: 10 titles in under 2 minutes).
private let baseTimeoutSeconds = 300
private let secondsPerTitle = 10
private let maxTimeoutSeconds = 4 * 60 * 60
/// 1 GB: one start charge ($0.10) instead of the actor's default two.
private let memoryMegabytes = 1024
/// The start ($0.10), and a little over $0.0005 a review, so a stuck run can't spend more.
private let startChargeUsd = 0.11
private let chargePerTitleUsd = 0.0006

/// There is no token, so Common Sense can't be asked.
public struct NoApifyToken: Error, CustomStringConvertible {
    public var description: String { "no Apify token in this build (local.properties apify.token)" }
}

/// `CommonSenseApi` through the Apify actor (`ApifyApi.actor`): one run per lookup, whatever the
/// number of titles (each run costs $0.10 to start, then $0.0005 a review). Checking reads the
/// results as they come; the run can carry on after it has everything, so the caller stops it.
public struct ApifyCommonSenseApi: CommonSenseApi {
    private let apify: ApifyApi

    public init(http: any HttpClient, keys: CommonSenseKeys) {
        apify = ApifyApi(token: keys.apifyToken, http: http)
    }

    public func start(titles: [String]) async throws -> CommonSenseLookup {
        try await run(.search(titles), count: titles.count)
    }

    public func startPages(pages: [String]) async throws -> CommonSenseLookup {
        try await run(.pages(pages), count: pages.count)
    }

    /// One run for `count` titles or pages; every page read is charged, even one that doesn't
    /// exist.
    private func run(_ input: CommonSenseInput, count: Int) async throws -> CommonSenseLookup {
        guard !apify.token.allSatisfy(\.isWhitespace) else { throw NoApifyToken() }
        // Rounded to a millionth: a price, not 0.11599999999999999.
        let maxChargeUsd =
            ((startChargeUsd + chargePerTitleUsd * Double(count)) * 1_000_000).rounded() / 1_000_000
        let run = try await apify.startRun(
            input: input,
            timeoutSeconds: min(maxTimeoutSeconds, baseTimeoutSeconds + secondsPerTitle * count),
            memoryMegabytes: memoryMegabytes,
            maxChargeUsd: maxChargeUsd,
        )
        return CommonSenseLookup(id: run.id, resultsId: run.defaultDatasetId)
    }

    public func check(lookup: CommonSenseLookup) async throws -> LookupProgress {
        // Status first: results read after it has ended are complete.
        let run = try await apify.run(runId: lookup.id)
        let results = try await apify.results(datasetId: lookup.resultsId)
        let state: LookupState = run.isRunning ? .running : run.succeeded ? .finished : .endedEarly
        return LookupProgress(matches: results.items.compactMap(toMatch), state: state)
    }

    public func stop(lookup: CommonSenseLookup) async throws {
        try await apify.abort(runId: lookup.id)
    }

    /// Nil for a page that isn't a review (a wrong URL comes back as "Oops!…" with nothing in it).
    private func toMatch(_ item: CommonSenseItem) -> CommonSenseMatch? {
        guard let page = item.url else { return nil }
        if item.releaseYear == nil && item.ageRecommendation == nil && item.overallRating == nil {
            return nil
        }
        let areas = ContentArea.allCases.compactMap { area in
            item.contentDomains[key(area)].map { ContentAreaLevel(area: area, level: $0) }
        }
        return CommonSenseMatch(
            query: item.matchedQuery ?? item.title,
            review: CommonSenseReview(
                url: page,
                title: item.title,
                year: item.releaseYear,
                mediaType: item.mediaType,
                ageRecommendation: item.ageRecommendation,
                officialRating: item.officialRating,
                overallRating: item.overallRating,
                parentsSay: item.parentsSay,
                kidsSay: item.kidsSay,
                verdict: item.verdict,
                contentAreas: areas,
            ),
        )
    }

    /// The actor's name for each content area.
    private func key(_ area: ContentArea) -> String {
        switch area {
            case .positiveMessages: "positive_messages"
            case .positiveRoleModels: "positive_role_models"
            case .diverseRepresentations: "diverse_representations"
            case .violence: "violence"
            case .sex: "sex"
            case .language: "language"
            case .consumerism: "consumerism"
            case .drinkingDrugsSmoking: "drinking_drugs_smoking"
        }
    }
}
