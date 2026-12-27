import SwiftMultiplatform

/// The player's named focus targets (Kotlin's `FocusMap`).
final class FocusMap {
    enum Target: Hashable { case playPause, settings }

    private var requesters: [Target: FocusRequester] = [:]

    func requester(_ target: Target) -> FocusRequester {
        if let requester = requesters[target] { return requester }
        let made = FocusRequester()
        requesters[target] = made
        return made
    }
}
