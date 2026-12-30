import SdkJellyfin
import SdkSession
import SwiftMultiplatformRuntime

/// What a browser is told to the server as. No file is played as it is (a video element sends no login), so everything comes
/// as HLS: H.264 up to 8 bits is copied into it as it is, with AAC or MP3 sound, and only what doesn't fit is encoded anew.
/// SDR only; picture subtitles are put into the video, text ones come as files.
func platformDevicePlayback() -> DevicePlayback { DevicePlayback { .browser } }

extension JellyfinCapabilities {
    static let browser = JellyfinCapabilities(
        videoDecoders: [JellyfinVideoDecoder(codec: "h264", maxWidth: 4096, maxHeight: 2304,
                                             profiles: ["baseline", "main", "high"], maxLevel: 52, maxBitDepth: 8)],
        audioCodecs: ["aac", "mp3"], containers: [], drawsPictureSubtitles: false, takesHevcStreams: false,
        textSubtitleFormats: ["vtt", "webvtt", "srt", "subrip"], playsDolbyVisionFiles: false)
}

/// A browser is not asked yet.
@Composable
func KnowsWhatThisDevicePlays() {}
