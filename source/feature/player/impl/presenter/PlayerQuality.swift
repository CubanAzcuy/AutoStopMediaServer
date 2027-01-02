import CoreNavigation
import CorePresenter
import CoreUILogic
import DataEmailApi
import DataLibraryApi
import FeatureMainApi
import FeaturePlayerApi
import SafeDI
import SdkApi
import SdkSession
import SwiftMultiplatformRuntime

// Which of the server's streams plays: by the viewer's wish, by what the network, server and screen
// keep up with, or by hand.
extension PlayerPresenter {
    /// The viewer picked a stream, or the one playing failed and this is the next. `error`: what
    /// the player says of it.
    func selectStream(_ index: Int, held: PlayerKept, player: PlaybackController?) {
        guard held.kept.value.streams.offered.indices.contains(index) else { return }
        if case .failed(let error)? = player?.engine.status {
            held.kept.value.steps.append("After an error\(errorCode(error)): another stream")
        }
        held.failure.value = nil
        held.kept.value.switchSmoothly = false
        held.kept.value.streams.selected = index
    }

    /// The stream doesn't keep up: on Auto, a smaller one if there is one.
    func stepDown(_ trouble: StreamTrouble, held: PlayerKept) {
        var next = held.kept.value
        guard next.wish == .auto, let playing = next.streams.playing, let now = rung(of: playing)
        else { return }
        let fullSize = playing.height == nil && now == .p1080
        guard choose(&next, playing: now, trouble: trouble) else { return }
        if trouble == .server { next.steppedForServer = true }
        if trouble == .network { next.networkCeiling = min(next.networkCeiling ?? now, now) }
        next.switchSmoothly = false
        next.steps.append(
            stepLine(
                from: fullSize ? nil : now,
                to: rung(of: next.streams.playing ?? playing),
                trouble,
            )
        )
        held.kept.value = next
    }

    /// The network has room (`bps` carried lately, nothing stalling): on Auto, after a step down
    /// for the network, one rung back up, gone over to without a pause.
    func stepUp(_ bps: Int, held: PlayerKept) {
        var next = held.kept.value
        guard next.wish == .auto, let playing = next.streams.playing, let now = rung(of: playing)
        else { return }
        guard choose(&next, playing: now, trouble: nil, roomBps: bps) else { return }
        next.switchSmoothly = true
        next.steps.append(
            """
            Auto: \(rungName(now)) up to \
            \(rung(of: next.streams.playing ?? playing).map { rungName($0) } ?? "?"), network has \
            room
            """
        )
        held.kept.value = next
    }

    func pickQuality(_ wish: QualityWish, held: PlayerKept, server: String) {
        launch.engines.saveQuality(wish.rawValue, server: server)
        var next = held.kept.value
        next.wish = wish
        // Auto is the server's order: its first.
        if wish == .auto { next.streams.selected = 0 }
        next.switchSmoothly = false
        next.networkCeiling = nil
        _ = choose(&next, playing: nil, trouble: nil)
        held.kept.value = next
    }

    /// Selects the stream `chooseQuality` picks; false: it stays.
    func choose(_ kept: inout Kept, playing: Rung?, trouble: StreamTrouble?, roomBps: Int? = nil)
        -> Bool
    {
        let offered = Set(Rung.allCases.filter { index(of: $0, in: kept.streams.offered) != nil })
        let film = kept.item.flatMap { versionOf($0, kept.streams.picks)?.bitrateBps }
            .map { Int($0) }
        let current = kept.streams.playing
        let fullSize =
            current.map {
                $0.height == nil && $0.method != .directPlay
                    && ($0.converted || !copiesPicture($0.url))
            } ?? false
        let situation = Situation(
            wish: kept.wish,
            playing: playing,
            offered: offered,
            filmBitrate: film,
            trouble: trouble,
            fullSizeConversion: playing != nil && fullSize,
            steppedForServer: kept.steppedForServer,
            networkCeiling: kept.networkCeiling,
            roomBps: roomBps,
        )
        guard let choice = chooseQuality(situation),
            let at = index(of: choice, in: kept.streams.offered)
        else { return false }
        kept.streams.selected = at
        return true
    }

    /// Has the server stop making the stream that is left, before it is asked for `next` (nil: none
    /// follows). In a task of its own: the screen going, or another switch meanwhile, must not cut
    /// the asking off.
    @discardableResult
    func endConversion(
        _ conversions: Conversions,
        for next: PlaybackStream?,
        library: any LibraryRepository,
    ) -> Task<Void, Never>? {
        guard let left = conversions.leaving(for: next) else { return nil }
        return Task { await library.endConversion(playSessionId: left) }
    }

    /// `from` nil: the film's own size, converted.
    private func stepLine(from: Rung?, to: Rung?, _ trouble: StreamTrouble) -> String {
        """
        Auto: \(from.map { rungName($0) } ?? "full size") to \(to.map { rungName($0) } ?? "?"), \
        \(troubleName(trouble))
        """
    }

    private func rungName(_ rung: Rung) -> String {
        switch rung {
            case .original: "original"
            case .p1080: "1080p"
            case .p720: "720p"
            case .p480: "480p"
        }
    }

    private func troubleName(_ trouble: StreamTrouble) -> String {
        switch trouble {
            case .network: "network too slow"
            case .server: "server too slow"
            case .frames: "frames dropped"
        }
    }

    /// The player's own code, when the error is one: its words may name the server.
    private func errorCode(_ error: String) -> String {
        error.hasPrefix("ERROR_CODE_") && error.allSatisfy { $0.isUppercase || $0 == "_" }
            ? " (\(error))" : ""
    }
}
