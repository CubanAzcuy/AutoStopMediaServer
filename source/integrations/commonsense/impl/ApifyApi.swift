import CoreBasics
import SwiftMultiplatformHttp

private let apifyBase = "https://api.apify.com/v2"
/// Reading a dataset of a few thousand reviews can take a while.
private let requestTimeoutSeconds: Double = 60

/// Apify answered with an error status.
struct ApifyFailure: Error, CustomStringConvertible {
    var status: Int
    var path: String

    var description: String { "Apify said \(status) for \(path)" }
}

/// The Apify calls the Common Sense lookups need, typed: start the actor, read the run, read its
/// results, stop it. On the app's HTTP client (`http`); `token` goes in a header, never the URL,
/// and isn't sent on to another address (redirects aren't followed).
struct ApifyApi {
    /// The Common Sense Media scraper the app uses (as in the Apify console).
    static let actor = "jungle_synthesizer~commonsensemedia-parental-content-rating-scraper"

    let token: String
    let http: any HttpClient

    /// Starts the actor on `input` (titles to search for, or review pages to read) with
    /// `memoryMegabytes` (it charges per GB at the start). Apify stops it after `timeoutSeconds`
    /// whatever it's doing, and it never costs more than `maxChargeUsd`.
    func startRun(
        input: CommonSenseInput,
        timeoutSeconds: Int,
        memoryMegabytes: Int,
        maxChargeUsd: Double,
    ) async throws -> ApifyRun {
        let path = "/actors/\(Self.actor)/runs"
        let query =
            "?timeout=\(timeoutSeconds)&memory=\(memoryMegabytes)&maxTotalChargeUsd=\(maxChargeUsd)"
        let body = Array(try JSONEncoder().encode(input))
        let response = try await send(path, query: query, method: "POST", body: body)
        return try JSONDecoder().decode(ApifyEnvelope.self, from: Data(response.body)).data
    }

    func run(runId: String) async throws -> ApifyRun {
        let response = try await send("/actor-runs/\(runId)")
        return try JSONDecoder().decode(ApifyEnvelope.self, from: Data(response.body)).data
    }

    /// What the run has found so far (the actor saves each review as it goes).
    func results(datasetId: String) async throws -> ApifyResults {
        let response = try await send("/datasets/\(datasetId)/items", query: "?clean=true")
        return try readItems(Data(response.body))
    }

    /// Stops the run: the actor doesn't always end by itself once it has everything.
    func abort(runId: String) async throws {
        _ = try await send("/actor-runs/\(runId)/abort", method: "POST")
    }

    private func send(
        _ path: String,
        query: String = "",
        method: String = "GET",
        body: [UInt8]? = nil,
    ) async throws -> HttpResponse {
        var headers: HttpHeaders = ["Authorization": "Bearer \(token)"]
        if body != nil { headers["Content-Type"] = "application/json" }
        var request = HttpRequest(
            apifyBase + path + query,
            method: method,
            headers: headers,
            body: body,
        )
        request.readTimeout = requestTimeoutSeconds
        request.followRedirects = false
        let response = try await http.send(request)
        guard response.isSuccessful else {
            throw ApifyFailure(status: response.status, path: "/v2" + path)
        }
        return response
    }
}

/// The actor's input: `titles` to search for, or `startUrls` (review pages) to read as they are; it
/// stops after `maxItems` reviews. Nils are left out of the JSON.
struct CommonSenseInput: Codable, Equatable {
    var titles: [String]?
    var startUrls: [StartUrl]?
    var maxItems: Int

    static func search(_ titles: [String]) -> CommonSenseInput {
        CommonSenseInput(titles: titles, maxItems: titles.count)
    }
    static func pages(_ urls: [String]) -> CommonSenseInput {
        CommonSenseInput(startUrls: urls.map { StartUrl(url: $0) }, maxItems: urls.count)
    }
}

struct StartUrl: Codable, Equatable {
    var url: String
}

struct ApifyEnvelope: Decodable {
    var data: ApifyRun
}

/// A run: READY, RUNNING, then SUCCEEDED, FAILED, TIMED-OUT or ABORTED.
struct ApifyRun: Decodable, Equatable {
    var id: String
    var status: String
    var defaultDatasetId: String

    var isRunning: Bool { status == "READY" || status == "RUNNING" }
    var succeeded: Bool { status == "SUCCEEDED" }
}

/// The rows that could be read, and how many couldn't.
struct ApifyResults {
    var items: [CommonSenseItem]
    var skipped: Int
}

/// A row that may not be one.
private struct OddRow: Decodable {
    var item: CommonSenseItem?

    init(from decoder: Decoder) throws {
        item = try? CommonSenseItem(from: decoder)
    }
}

/// Reads the rows one by one, so one odd row doesn't lose the rest; a row with no title is skipped
/// too.
func readItems(_ rows: Data) throws -> ApifyResults {
    let read = try JSONDecoder().decode([OddRow].self, from: rows)
    let items = read.compactMap(\.item).filter { !$0.title.allSatisfy(\.isWhitespace) }
    return ApifyResults(items: items, skipped: read.count - items.count)
}

/// One review as the actor saves it.
struct CommonSenseItem: Decodable {
    var title: String
    var releaseYear: Int?
    var mediaType: String?
    var ageRecommendation: Int?
    var officialRating: String?
    var overallRating: Int?
    var parentsSay: Int?
    var kidsSay: Int?
    var verdict: String?
    var url: String?
    var matchedQuery: String?
    var contentDomains: [String: Int]

    enum CodingKeys: String, CodingKey {
        case title
        case releaseYear = "release_year"
        case mediaType = "media_type"
        case ageRecommendation = "age_recommendation"
        case officialRating = "mpaa_esrb_rating"
        case overallRating = "csm_overall_rating"
        case parentsSay = "parents_say_rating"
        case kidsSay = "kids_say_rating"
        case verdict = "one_line_verdict"
        case url = "csm_url"
        case matchedQuery = "matched_query"
        case contentDomains = "content_domains"
    }

    init(from decoder: Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        title = try row.decodeIfPresent(String.self, forKey: .title) ?? ""
        releaseYear = try row.decodeIfPresent(LenientInt.self, forKey: .releaseYear)?.value
        mediaType = try row.decodeIfPresent(String.self, forKey: .mediaType)
        ageRecommendation = try row.decodeIfPresent(LenientInt.self, forKey: .ageRecommendation)?
            .value
        officialRating = try row.decodeIfPresent(String.self, forKey: .officialRating)
        overallRating = try row.decodeIfPresent(LenientInt.self, forKey: .overallRating)?.value
        parentsSay = try row.decodeIfPresent(LenientInt.self, forKey: .parentsSay)?.value
        kidsSay = try row.decodeIfPresent(LenientInt.self, forKey: .kidsSay)?.value
        verdict = try row.decodeIfPresent(String.self, forKey: .verdict)
        url = try row.decodeIfPresent(String.self, forKey: .url)
        matchedQuery = try row.decodeIfPresent(String.self, forKey: .matchedQuery)
        contentDomains =
            try row.decodeIfPresent(ContentDomains.self, forKey: .contentDomains)?.levels ?? [:]
    }
}
