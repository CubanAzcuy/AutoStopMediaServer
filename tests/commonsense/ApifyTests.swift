// swiftlint:disable line_length - test fixtures and expected output, kept as they are on the wire or the screen
import CoreStorageApi
import Foundation
import IntegrationsCommonSenseApi
import SwiftMultiplatformHttp
import XCTest

@testable import IntegrationsCommonSenseImpl

private func apify(_ replies: [String: FakeHttp.Reply]) -> FakeHttp {
    FakeHttp { request in
        let path = String(request.url.split(separator: "?")[0])
        return replies.first { path.hasSuffix($0.key) }?.value ?? FakeHttp.Reply("", status: 404)
    }
}

private func runReply(_ status: String) -> FakeHttp.Reply {
    FakeHttp.Reply(
        #"{"data": {"id": "run-1", "status": "\#(status)", "defaultDatasetId": "data-1"}}"#
    )
}

final class ApifyRowsTests: XCTestCase {
    func testOneOddRowDoesNotLoseTheRest() throws {
        let rows = """
            [
              {"title": "The Blue Kettle", "release_year": "2001", "age_recommendation": 8, "parents_say_rating": 4.5, "kids_say_rating": "N/A"},
              {"title": "", "release_year": 1999},
              {"release_year": 1999},
              "not a row",
              {"title": {"odd": true}},
              {"title": "Paper Harbour", "release_year": null, "csm_overall_rating": {"odd": true}}
            ]
            """
        let results = try readItems(Data(rows.utf8))
        XCTAssertEqual(results.items.map(\.title), ["The Blue Kettle", "Paper Harbour"])
        XCTAssertEqual(results.skipped, 4)
        let kettle = results.items[0]
        XCTAssertEqual(kettle.releaseYear, 2001)
        XCTAssertEqual(kettle.ageRecommendation, 8)
        XCTAssertEqual(kettle.parentsSay, 5)
        XCTAssertNil(kettle.kidsSay)
        XCTAssertNil(results.items[1].releaseYear)
        XCTAssertNil(results.items[1].overallRating)
    }
}

final class CommonSenseItemTests: XCTestCase {
    /// A record as the actor sends it: content_domains is a string holding JSON.
    func testReadsTheContentLevelsFromTheirString() throws {
        let output = #"""
            [{"title": "Zootopia", "release_year": 2016, "media_type": "movie", "age_recommendation": 8, "mpaa_esrb_rating": "PG",
              "csm_overall_rating": 4, "parents_say_rating": 4, "kids_say_rating": 4, "one_line_verdict": "Charming.",
              "csm_url": "https://www.commonsensemedia.org/movie-reviews/zootopia", "matched_query": "Zootopia",
              "content_domains": "{\"positive_messages\":4,\"positive_role_models\":4,\"violence\":3,\"sex\":1,\"language\":2,\"consumerism\":1,\"drinking_drugs_smoking\":0,\"diverse_representations\":2}"}]
            """#
        let item = try XCTUnwrap(try readItems(Data(output.utf8)).items.first)
        XCTAssertEqual(item.title, "Zootopia")
        XCTAssertEqual(item.ageRecommendation, 8)
        XCTAssertEqual(item.contentDomains["violence"], 3)
        XCTAssertEqual(item.contentDomains.count, 8)
    }

    func testReadsAnObjectToo() throws {
        let item = try XCTUnwrap(
            try readItems(
                Data(
                    #"[{"title": "Bluey", "content_domains": {"violence": 1, "language": "n/a"}}]"#
                        .utf8
                )
            )
            .items.first
        )
        XCTAssertEqual(item.contentDomains, ["violence": 1])
    }
}

final class ApifyCommonSenseApiTests: XCTestCase {
    private let token = "token-placeholder"

    private func api(_ http: FakeHttp) -> ApifyCommonSenseApi {
        ApifyCommonSenseApi(http: http, keys: CommonSenseKeys(apifyToken: token))
    }

    func testStartsOneRunWithItsLimitsAndTheTokenInAHeader() async throws {
        let http = apify(["/runs": runReply("READY")])
        let lookup = try await api(http).start(titles: ["Heat", "Arrival"])
        XCTAssertEqual(lookup, CommonSenseLookup(id: "run-1", resultsId: "data-1"))
        let request = try XCTUnwrap(http.requests.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(
            request.url,
            "https://api.apify.com/v2/actors/\(ApifyApi.actor)/runs?timeout=320&memory=1024&maxTotalChargeUsd=0.1112",
        )
        XCTAssertEqual(request.headers["Authorization"], "Bearer \(token)")
        XCTAssertFalse(request.url.contains(token))
        XCTAssertFalse(request.followRedirects)
        let body = try JSONDecoder().decode(CommonSenseInput.self, from: Data(request.body ?? []))
        XCTAssertEqual(body, CommonSenseInput(titles: ["Heat", "Arrival"], maxItems: 2))
        XCTAssertFalse(String(decoding: request.body ?? [], as: UTF8.self).contains("startUrls"))
    }

    func testPagesAreSentAsStartUrls() async throws {
        let http = apify(["/runs": runReply("READY")])
        _ = try await api(http)
            .startPages(pages: ["https://www.commonsensemedia.org/movie-reviews/heat"])
        let body = try JSONDecoder()
            .decode(CommonSenseInput.self, from: Data(http.requests[0].body ?? []))
        XCTAssertEqual(
            body.startUrls,
            [StartUrl(url: "https://www.commonsensemedia.org/movie-reviews/heat")],
        )
        XCTAssertNil(body.titles)
    }

    func testACheckReadsTheRunThenItsReviewsAndLeavesOutPagesThatAreNone() async throws {
        let rows = """
            [{"title": "Heat", "release_year": 1995, "csm_url": "https://www.commonsensemedia.org/movie-reviews/heat",
              "content_domains": {"violence": 5, "sex": 3}},
             {"title": "Oops!", "csm_url": "https://www.commonsensemedia.org/movie-reviews/none"},
             {"title": "No page", "release_year": 2000}]
            """
        let http = apify([
            "/actor-runs/run-1": runReply("RUNNING"),
            "/datasets/data-1/items": FakeHttp.Reply(rows),
        ])
        let progress = try await api(http)
            .check(lookup: CommonSenseLookup(id: "run-1", resultsId: "data-1"))
        XCTAssertEqual(progress.state, .running)
        XCTAssertEqual(progress.matches.map(\.query), ["Heat"])
        XCTAssertEqual(
            progress.matches.first?.review.contentAreas,
            [
                ContentAreaLevel(area: .violence, level: 5),
                ContentAreaLevel(area: .sex, level: 3),
            ],
        )
        XCTAssertTrue(http.requests[0].url.hasSuffix("/actor-runs/run-1"))
        XCTAssertTrue(http.requests[1].url.hasSuffix("/datasets/data-1/items?clean=true"))
    }

    func testARunsStatusSaysWhereTheLookupIs() async throws {
        for (status, state) in [
            ("READY", LookupState.running), ("SUCCEEDED", .finished), ("TIMED-OUT", .endedEarly),
            ("ABORTED", .endedEarly),
        ] {
            let http = apify([
                "/actor-runs/run-1": runReply(status),
                "/datasets/data-1/items": FakeHttp.Reply("[]"),
            ])
            let progress = try await api(http)
                .check(lookup: CommonSenseLookup(id: "run-1", resultsId: "data-1"))
            XCTAssertEqual(progress.state, state, status)
        }
    }

    func testStopAbortsAndAnErrorStatusThrowsWithoutTheToken() async throws {
        let http = apify(["/actor-runs/run-1/abort": runReply("ABORTING")])
        try await api(http).stop(lookup: CommonSenseLookup(id: "run-1", resultsId: "data-1"))
        XCTAssertEqual(http.requests.first?.method, "POST")
        do {
            try await api(http).stop(lookup: CommonSenseLookup(id: "other", resultsId: "data-1"))
            XCTFail("no error")
        } catch {
            XCTAssertEqual(
                String(describing: error),
                "Apify said 404 for /v2/actor-runs/other/abort",
            )
        }
    }

    func testWithoutATokenNothingIsAsked() async throws {
        let http = apify([:])
        do {
            _ = try await ApifyCommonSenseApi(http: http, keys: CommonSenseKeys())
                .start(titles: ["Heat"])
            XCTFail("no error")
        } catch {
            XCTAssertTrue(error is NoApifyToken)
        }
        XCTAssertTrue(http.requests.isEmpty)
    }
}
