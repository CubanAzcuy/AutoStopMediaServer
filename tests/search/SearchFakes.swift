import CoreAiApi
import CoreNavigation
import FeatureShellFakes
import Foundation
import SdkApi
import SdkSession

/// A model that says what the test sets; `gate` holds its answer back until opened.
final class FakeLanguageModel: LanguageModel, @unchecked Sendable {
    var reply: String?
    var canAnswer: Bool
    let statusHolder: StateHolder<ModelStatus>
    var hold = false
    private let lock = NSLock()
    private var asked: [String] = []
    private var started = 0
    var instructions: [String] { lock.withLock { asked } }
    var downloads: Int { lock.withLock { started } }

    init(reply: String? = nil, canAnswer: Bool = true, status: ModelStatus = .ready) {
        self.reply = reply
        self.canAnswer = canAnswer
        statusHolder = StateHolder(status)
    }

    var displayName: String { "Test model" }
    var downloadBytes: Int64 { 0 }
    var status: ModelStatus { statusHolder.value }
    func observeStatus() -> AsyncStream<ModelStatus> { statusHolder.values }
    func startDownload() { lock.withLock { started += 1 } }
    func unload() async {}

    func answer(_ instruction: String, maxTokens: Int, temperature: Double) async -> String? {
        lock.withLock { asked.append(instruction) }
        while hold && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
        return canAnswer ? reply : nil
    }
}

func film(
    _ id: String,
    _ name: String,
    year: Int? = 2015,
    type: ItemType = .movie,
    minutes: Int? = 90,
) -> MediaItem {
    var item = MediaItem(id: id, name: name, year: year, type: type, libraryId: nil)
    item.runtime = minutes.map { .seconds($0 * 60) }
    return item
}
