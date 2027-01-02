import CoreAiApi
import Foundation
import SdkApi
import SwiftMultiplatformHttp
import XCTest

@testable import CoreAiImpl

/// The requests a made-up Gemini got.
private final class Asked: @unchecked Sendable {
    var requests: [HttpRequest] = []
}

private struct Model: RankedLanguageModel {
    var displayName: String
    var priority: Int
    var reply: String?
    var canAnswer = true
    var downloadBytes: Int64 = 0
    let asked = Asked()
    var status: ModelStatus { .ready }
    func observeStatus() -> AsyncStream<ModelStatus> { AsyncStream { $0.finish() } }
    func startDownload() {}
    func unload() async {}

    func answer(_ instruction: String, maxTokens: Int, temperature: Double) async -> String? {
        asked.requests.append(HttpRequest(instruction))
        return reply
    }
}

final class AiTests: XCTestCase {
    private let asked = Asked()

    private func gemini(key: String = "made-up-key", _ reply: FakeHttp.Reply) -> GeminiModel {
        let asked = asked
        return GeminiModel(
            http: FakeHttp { request in
                asked.requests.append(request)
                return reply
            },
            apiKey: key,
        )
    }

    private func ranked(_ models: [Model]) -> RankedLanguageModels {
        RankedLanguageModels(geminiModel: gemini(.init("{}")), models: models)
    }

    func testTheInstructionIsSentWithTheKeyInAHeaderAndOnlyThat() async throws {
        let model = gemini(
            .init(
                #"{"candidates":[{"content":{"parts":[{"text":" Con Air "},{"text":"(1997) "}]}}]}"#
            )
        )
        let answer = await model.answer("Which film?", maxTokens: 90, temperature: 0)
        XCTAssertEqual(answer, "Con Air (1997)")
        let request = try XCTUnwrap(asked.requests.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.headers["X-goog-api-key"], "made-up-key")
        XCTAssertFalse(request.url.contains("made-up-key"))
        XCTAssertFalse(request.followRedirects)
        XCTAssertEqual(request.callTimeout.map { $0 <= 20 }, true)
        let body = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(request.body ?? [])) as? [String: Any]
        )
        XCTAssertEqual(body.keys.sorted(), ["contents", "generationConfig"])
        let sent = try JSONDecoder().decode(GeminiRequest.self, from: Data(request.body ?? []))
        XCTAssertEqual(sent.contents, [.init(parts: [.init(text: "Which film?")])])
        XCTAssertEqual(sent.generationConfig, .init(temperature: 0, maxOutputTokens: 90))
    }

    func testWithoutAKeyNothingIsSent() async {
        let model = gemini(key: "", .init("{}"))
        XCTAssertFalse(model.canAnswer)
        let answer = await model.answer("?", maxTokens: 10, temperature: 0)
        XCTAssertNil(answer)
        XCTAssertEqual(asked.requests.count, 0)
        XCTAssertFalse(RankedLanguageModels(geminiModel: model).canAnswer)
    }

    func testAnErrorATimeoutOrNothingSaidIsNoAnswer() async {
        for reply in [
            FakeHttp.Reply(#"{"error":{}}"#, status: 500), FakeHttp.Reply(error: .timeout),
            FakeHttp.Reply(#"{"candidates":[]}"#),
            FakeHttp.Reply("not json"), FakeHttp.Reply(error: .network("offline")),
        ] {
            let answer = await gemini(reply).answer("?", maxTokens: 10, temperature: 0)
            XCTAssertNil(answer)
        }
    }

    func testTheHighestRankedThatCanAnswerAnswers() async {
        let cloud = Model(displayName: "cloud", priority: 100, reply: "Con Air (1997)")
        let box = Model(displayName: "box", priority: 10, reply: "The Rock (1996)")
        let answer = await ranked([box, cloud]).answer("?")
        XCTAssertEqual(answer, "Con Air (1997)")
        XCTAssertEqual(box.asked.requests.count, 0)
    }

    func testOneThatCantOrDoesntAnswerIsPassedOver() async {
        let cant = Model(displayName: "cant", priority: 100, reply: "x", canAnswer: false)
        let blank = Model(displayName: "blank", priority: 50, reply: "  ")
        let box = Model(displayName: "box", priority: 10, reply: "The Rock (1996)")
        let answer = await ranked([cant, blank, box]).answer("?")
        XCTAssertEqual(answer, "The Rock (1996)")
        XCTAssertEqual(cant.asked.requests.count, 0)
        XCTAssertEqual(blank.asked.requests.count, 1)
    }

    func testTheDownloadingModelIsWhatTheAppDownloads() {
        let models = ranked([
            Model(displayName: "cloud", priority: 100),
            Model(displayName: "box", priority: 10, downloadBytes: 700),
        ])
        XCTAssertEqual(models.displayName, "box")
        XCTAssertEqual(models.downloadBytes, 700)
    }
}
