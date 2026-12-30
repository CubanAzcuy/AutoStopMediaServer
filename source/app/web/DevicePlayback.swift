import SdkJellyfin
import SdkSession
import SwiftMultiplatformRuntime
import SwiftMultiplatformVideoBrowser

/// What a browser is told to the server as. No file is played as it is (a video element sends no login), so everything comes
/// as HLS. The browser is asked what it plays: that is copied into the stream, the rest is encoded anew to H.264, no larger
/// than 1080p. Picture subtitles are put into the video, text ones come as files.
func platformDevicePlayback() -> DevicePlayback {
    DevicePlayback {
        let support = await WebVideoSupport.asking(BrowserMediaAbilities())
        return .streamsOnly(videoDepths: support.video, audio: support.audio, audioChannels: support.audioChannels,
                            hdr10: support.hdr10, hlg: support.hlg)
    }
}

/// A browser is asked when a video is.
@Composable
func KnowsWhatThisDevicePlays() {}
