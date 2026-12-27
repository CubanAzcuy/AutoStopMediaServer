/// Fixed lists for the players that can't say what the device plays (the video library's `DeviceMedia` is Android's only). The app picks
/// one by the platform it is built for.
public extension JellyfinCapabilities {
    /// iPhone, iPad and Apple TV: AetherEngine (FFmpeg) reads every container; HEVC and H.264 in hardware. No picture subtitles: the
    /// video library hands them over but has nothing that draws them there.
    static let appleEngine = JellyfinCapabilities(
        videoDecoders: [h264UpTo4K, hevcUpTo4K, JellyfinVideoDecoder(codec: "mpeg2video"), JellyfinVideoDecoder(codec: "mpeg4"),
                        JellyfinVideoDecoder(codec: "vc1")],
        audioCodecs: ["aac", "mp3", "mp2", "ac3", "eac3", "flac", "opus", "vorbis", "alac", "truehd", "dts"],
        hdrTypes: [.hdr10, .hlg], drawsPictureSubtitles: false)

    /// The Mac (Catalyst): AVPlayer, which reads MP4 and QuickTime only.
    static let appleAVPlayer = JellyfinCapabilities(
        videoDecoders: [h264UpTo4K, hevcUpTo4K], audioCodecs: ["aac", "mp3", "ac3", "eac3", "alac", "flac"], hdrTypes: [.hdr10, .hlg],
        containers: ["mp4", "m4v", "mov"], drawsPictureSubtitles: false, takesHevcStreams: false)

    /// Linux: libmpv reads and draws nearly everything, and tone maps HDR.
    static let libmpv = JellyfinCapabilities(
        videoDecoders: [h264UpTo4K, hevcUpTo4K, JellyfinVideoDecoder(codec: "av1"), JellyfinVideoDecoder(codec: "vp9"),
                        JellyfinVideoDecoder(codec: "mpeg2video"), JellyfinVideoDecoder(codec: "mpeg4"), JellyfinVideoDecoder(codec: "vc1")],
        audioCodecs: ["aac", "mp3", "mp2", "ac3", "eac3", "flac", "opus", "vorbis", "alac", "truehd", "dts"], hdrTypes: [.hdr10, .hlg])

    private static let h264UpTo4K = JellyfinVideoDecoder(codec: "h264", maxWidth: 4096, maxHeight: 2304,
                                                         profiles: ["baseline", "main", "high"], maxLevel: 52)
    private static let hevcUpTo4K = JellyfinVideoDecoder(codec: "hevc", maxWidth: 4096, maxHeight: 2304, profiles: ["main", "main 10"],
                                                         maxLevel: 183)
}
