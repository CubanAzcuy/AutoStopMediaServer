/// Kept behind where it's playing, so rewinding over it doesn't fetch it again. It counts towards
/// `videoBufferBytes`.
let videoBackBufferMs = 30_000

/// The buffer's part of the app's memory. Media3's own limit is 144 MB, and a SHIELD gives an app
/// 192 MB for everything.
private let bufferPart = 0.4

/// The most a video is buffered on a device that gives the app `appMemoryMB`; nil (the player's own
/// limit) when that isn't known.
func videoBufferBytes(appMemoryMB: Int) -> Int? {
    appMemoryMB > 0 ? Int(Double(appMemoryMB) * bufferPart) * 1024 * 1024 : nil
}
