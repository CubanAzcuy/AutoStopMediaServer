import JavaScriptKit
import SdkJellyfin
import SdkSession
import SwiftMultiplatformRuntime

/// What a browser is told to the server as: what Jellyfin's own web client would tell it (see
/// `browserProfile`), so a file the browser takes is played as it is, and the rest is repackaged or
/// converted. Here only the browser is asked.
func platformDevicePlayback() -> DevicePlayback {
    DevicePlayback { .browser(await askedBrowser()) }
}

/// A browser is asked when a video is.
@Composable
func KnowsWhatThisDevicePlays() {}

@MainActor
private func askedBrowser() -> JellyfinBrowser {
    let navigator = JSObject.global.navigator.object
    var plays: Set<String> = []
    if let video = JSObject.global.document.object?.createElement?("video").object,
        let canPlayType = video.canPlayType.function
    {
        for question in JellyfinBrowser.questions {
            let answer = canPlayType(this: video, question).string ?? ""
            if !answer.isEmpty && answer != "no" { plays.insert(question) }
        }
    }
    return JellyfinBrowser(
        userAgent: navigator?.userAgent.string ?? "",
        touchPoints: Int(navigator?.maxTouchPoints.number ?? 0),
        plays: plays,
        speakers: soundChannels(),
    )
}

@MainActor
private func soundChannels() -> Int {
    // Never started: it is only asked what the output has.
    guard
        let audio =
            (JSObject.global.AudioContext.function ?? JSObject.global.webkitAudioContext.function)?
            .new()
    else { return 0 }
    let channels = audio.destination.maxChannelCount.number.map { Int($0) } ?? 0
    _ = audio.close?()
    return channels
}
