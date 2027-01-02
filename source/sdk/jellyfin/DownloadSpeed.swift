import SwiftMultiplatformHttp

/// How long a measured speed is believed.
private let speedKeptFor = Duration.seconds(300)
/// What a server is taken for that doesn't send a megabyte in two seconds.
private let slowestSpeed = 2_000_000

/// Each server's last measured speed, and the measuring going on, so that two askers share one.
actor DownloadSpeeds {
    private var known: [String: (bits: Int, at: ContinuousClock.Instant)] = [:]
    private var running: [String: Task<Int?, Never>] = [:]
    private var near: [String: (inNetwork: Bool, at: ContinuousClock.Instant)] = [:]

    /// Whether `server` takes this device to be on its own network, asked as rarely as the speed is
    /// measured: it is one more question before every video otherwise. No answer counts as not, and
    /// is asked again.
    func isInNetwork(of server: String, ask: @Sendable () async -> Bool?) async -> Bool {
        if let last = near[server], last.at.duration(to: .now) < speedKeptFor {
            return last.inNetwork
        }
        guard let answer = await ask() else { return false }
        near[server] = (answer, .now)
        return answer
    }

    func speed(of server: String, measure: @escaping @Sendable () async -> Int?) async -> Int? {
        if let last = known[server], last.at.duration(to: .now) < speedKeptFor { return last.bits }
        let task = running[server] ?? Task { await measure() }
        running[server] = task
        let bits = await task.value
        running[server] = nil
        if let bits { known[server] = (bits, .now) }
        return bits
    }
}

/// Jellyfin's own test (GET /Playback/BitrateTest, signed in): a megabyte, and where that was
/// quick, eight more. What arrives is counted, since the server may send more than was asked.
func measureSpeed(_ http: any HttpClient, baseUrl: String, headers: [String: String]) async -> Int?
{
    var base = baseUrl
    while base.hasSuffix("/") { base.removeLast() }

    func fetch(_ size: Int, within: Double) async throws -> (bits: Int, seconds: Double) {
        var request = HttpRequest("\(base)/Playback/BitrateTest?Size=\(size)")
        for (name, value) in headers { request.headers[name] = value }
        request.callTimeout = within
        let start = ContinuousClock.now
        let response = try await http.send(request)
        guard response.isSuccessful, !response.body.isEmpty else {
            throw HttpError.network("no test download")
        }
        let took = start.duration(to: .now).components
        let seconds = max(Double(took.seconds) + Double(took.attoseconds) / 1e18, 0.001)
        // An `Int` has 32 bits in a browser: a megabyte within 3 ms would not fit, and stop the
        // app.
        return (Int(min(Double(response.body.count) * 8 / seconds, 2_000_000_000)), seconds)
    }

    do {
        let first = try await fetch(1_000_000, within: 2)
        guard first.seconds < 0.4 else { return first.bits }
        return (try? await fetch(8_000_000, within: 2 - first.seconds))?.bits ?? first.bits
    } catch HttpError.timeout {
        return slowestSpeed
    } catch {
        return nil
    }
}
