import CoreStorageApi
import DataEmailApi
import DataLibraryApi
import FeaturePlayerApi
import Foundation
import SdkApi
import SdkSession

@testable import FeaturePlayerImpl

/// Records what it's told; it says it's at `positionMs`.
final class FakeEngine: VideoEngine {
    var positionMs: Int64 = 0
    var status = VideoStatus.buffering
    var playWhenReady = true
    var tracks: [VideoEngineTrack] = []
    var subtitleText = ""
    var opened: [VideoSource] = []
    var pausedAtOpen: [Bool] = []
    var seeks: [Int64] = []
    /// For each of `seeks`, whether it was to the place itself or to a keyframe nearby.
    var exact: [Bool] = []
    var speeds: [Float] = []
    var muted = false
    /// Each change to what the system's keys may do.
    var sessionGoesBack: [Bool] = []
    var released = false
    /// What was gone over to without a pause.
    var switched: [VideoSource] = []

    func switchTo(_ source: VideoSource) {
        switched.append(source)
        positionMs = source.startPositionMs
    }
    func open(_ source: VideoSource) {
        opened.append(source)
        pausedAtOpen.append(false)
        playWhenReady = true
        status = .playing
        positionMs = source.startPositionMs
    }
    func play() {
        playWhenReady = true
        status = .playing
    }
    func pause() {
        playWhenReady = false
        status = .paused
        if !pausedAtOpen.isEmpty { pausedAtOpen[pausedAtOpen.count - 1] = true }
    }
    func seek(toMs: Int64, exact: Bool) {
        seeks.append(toMs)
        self.exact.append(exact)
        positionMs = toMs
    }
    func setSpeed(_ speed: Float) { speeds.append(speed) }
    func setMuted(_ muted: Bool) { self.muted = muted }
    func setSessionGoesBack(_ on: Bool) { sessionGoesBack.append(on) }
    func selectAudio(_ trackId: String) {}
    func selectSubtitle(_ trackId: String?) {}
    func release() { released = true }
}

final class FakeEngines: VideoEngineFactory, @unchecked Sendable {
    var made: [FakeEngine] = []
    var options: [VideoEngineOptions] = []
    var drawsPictureSubtitles = true
    var drawsPgsFiles = false
    var sendsLoginWithFiles = true
    var keepsPlayingWhileHidden = false

    func makeEngine(options: VideoEngineOptions) -> any VideoEngine {
        let engine = FakeEngine()
        made.append(engine)
        self.options.append(options)
        return engine
    }
}

final class PlayerRepository: LibraryRepository, @unchecked Sendable {
    var item: ApiResult<MediaItem>
    var streamsAnswer: ApiResult<[PlaybackStream]>
    var next: MediaItem?
    var previous: MediaItem?
    var choices: [String: ItemChoice] = [:]
    var reports: [PlaybackReport] = []
    var asked: [Picks] = []
    /// The play sessions whose conversion was ended.
    var ended: [String] = []
    var onEnd: (@MainActor () -> Void)?

    init(
        item: MediaItem,
        streams: ApiResult<[PlaybackStream]>,
        next: MediaItem? = nil,
        previous: MediaItem? = nil,
    ) {
        self.item = .content(item)
        streamsAnswer = streams
        self.next = next
        self.previous = previous
    }

    private var unused: ApiError { .notSupported(what: "browse") }

    func details(itemId: String) async -> ApiResult<MediaItem> { item }
    func possibleStreams(itemId: String, versionId: String?, audioId: String?, subtitleId: String?)
        async -> ApiResult<[PlaybackStream]>
    {
        asked.append(Picks(versionId: versionId, audioId: audioId, subtitleId: subtitleId))
        return streamsAnswer
    }
    func nextEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .content(next) }
    func previousEpisode(episodeId: String) async -> ApiResult<MediaItem?> { .content(previous) }
    func reportPlayback(report: PlaybackReport) { reports.append(report) }
    func endConversion(playSessionId: String) async {
        await MainActor.run {
            ended.append(playSessionId)
            onEnd?()
        }
    }
    func choice(itemId: String) async throws -> ItemChoice? { choices[itemId] }
    func saveChoice(itemId: String, choice: ItemChoice) async throws { choices[itemId] = choice }

    func fetchHome() async -> ApiResult<Shelves> { .error(unused) }
    func fetchAll(type: LibraryType) async -> ApiResult<[MediaItem]> { .error(unused) }
    func favorites() async -> ApiResult<[MediaItem]> { .error(unused) }
    func randomItems(type: LibraryType, count: Int) async -> ApiResult<[MediaItem]> {
        .error(unused)
    }
    func randomEpisodes(count: Int) async -> ApiResult<[MediaItem]> { .error(unused) }
    func search(query: String) async -> ApiResult<[MediaItem]> { .error(unused) }
    func similar(itemId: String, limit: Int) async -> ApiResult<[MediaItem]> { .error(unused) }
    func extras(itemId: String) async -> ApiResult<[Extra]> { .error(unused) }
    func episodes(seriesId: String) async -> ApiResult<[MediaItem]> { .error(unused) }
    func setPlayed(itemId: String, played: Bool) async -> ApiResult<Void> { .error(unused) }
    func setFavorite(itemId: String, favorite: Bool) async -> ApiResult<Void> { .error(unused) }
    func rewatched(limit: Int) async throws -> [MediaItem] { [] }
    var playedThisSignIn: Set<String> { [] }
}

final class FakeEndings: EndingReports, @unchecked Sendable {
    var reported: [String] = []

    func report(item: MediaItem, positionMs: Int64, onSaved: @escaping @Sendable () -> Void) {
        reported.append("\(item.id) \(positionMs)")
        onSaved()
    }
}

final class FakeEndingEmails: EndingReportEmails, @unchecked Sendable {
    var asked = 0

    func sendUnsent() { asked += 1 }
}

final class PlayerProviders: LibraryProviders, @unchecked Sendable {
    let library: SessionLibrary

    init(_ library: SessionLibrary) { self.library = library }
    func library(for graph: SessionGraph) -> SessionLibrary { library }
}
