import DataLibraryApi
import SdkApi

/// What the server is told about playback: one play session at a time, started by the first
/// `playing` of a stream and ended by `stop` (or by another stream taking its place). The
/// repository sends the reports in the session's scope, so the last one goes as the screen does.
/// The events in the reports passed in don't matter: each is set here.
final class PlaybackReporter {
    private let library: any LibraryRepository
    /// The play session as last reported; nil: none is open.
    private var open: PlaybackReport?

    init(library: any LibraryRepository) { self.library = library }

    /// `now` is what's playing: starts its play session (ending another's), or says where it is.
    func playing(_ now: PlaybackReport) {
        switching(to: now.stream, position: now.position)
        var report = now
        report.event = open == nil ? .started : .progress
        send(report)
    }

    /// Other tracks on the same stream: says so, if its session is open.
    func changed(_ now: PlaybackReport) {
        guard open?.stream == now.stream else { return }
        var report = now
        report.event = .progress
        send(report)
    }

    /// Paused or playing again, at `position`.
    func paused(position: Duration, paused: Bool) {
        guard var report = open else { return }
        report.event = .progress
        report.position = position
        report.paused = paused
        send(report)
    }

    /// `stream` is about to play: an open session of another one ends at `position`.
    func switching(to stream: PlaybackStream, position: Duration) {
        if let open, open.stream != stream { stop(position: position) }
    }

    /// Ends the open session, if any, at `position`.
    func stop(position: Duration) {
        if var report = open {
            report.event = .stopped
            report.position = position
            report.paused = true
            library.reportPlayback(report: report)
        }
        open = nil
    }

    private func send(_ report: PlaybackReport) {
        open = report
        library.reportPlayback(report: report)
    }
}
