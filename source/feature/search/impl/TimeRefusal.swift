import DataLibraryApi
import FeatureMainApi
import SdkApi

/// Why `item` can't start in the time left, for both searches; nil when it can (always, untimed).
func refusalOf(_ item: MediaItem, clock: any WatchClock) -> String? {
    if clock.session == .unlimited { return nil }
    guard let length = item.lengthLeft else {
        return "Length unknown: can't play on a timed account"
    }
    return clock.fits(length) ? nil : "Not enough time left for this one"
}

/// Where a result plays from: where it stopped.
func startMsOf(_ item: MediaItem) -> Int64 {
    let position = item.userData.resumePosition ?? .zero
    return position.components.seconds * 1000 + position.components.attoseconds
        / 1_000_000_000_000_000
}
