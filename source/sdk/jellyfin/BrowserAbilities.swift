/// The codec lists jellyfin-web builds from the answers.
struct BrowserAbilities {
    var kind: BrowserKind
    var plays: Set<String>
    var channels = 2
    var safariOpus = false
    var fileAudio: [String] = []
    var webmAudio = ["vorbis"]
    var tsAudio: [String] = []
    var fragmentedAudio: [String] = []
    var mp4Video: [String] = []
    var webmVideo: [String] = []
    var tsVideo: [String] = []
    var fragmentedVideo: [String] = []

    var hevc: Bool { Question.hevc.contains(where: can) }
    var av1: Bool { Question.av1.allSatisfy(can) }

    init(_ browser: JellyfinBrowser) {
        kind = BrowserKind(userAgent: browser.userAgent, touchPoints: browser.touchPoints)
        plays = browser.plays
        channels = physicalChannels(browser.speakers)
        safariOpus = kind.safari && kind.version >= 17 && can(Question.opusInCaf)
        addAudio()
        addVideo()
    }

    func can(_ question: String) -> Bool { plays.contains(question) }

    private var ac3: Bool { can(Question.ac3) }
    private var eac3: Bool { can(Question.eac3) }

    private func physicalChannels(_ speakers: Int) -> Int {
        let surround = kind.safari || kind.chrome || kind.edge || kind.firefox
        if (ac3 || eac3) && surround { return max(speakers, 6) }
        if speakers > 2 { return surround ? speakers : 2 }
        if speakers > 0 { return speakers }
        return surround ? 6 : 2
    }

    private mutating func addAudio() {
        let mp3 = can(Question.mp3In4D) || can(Question.mp3In6B) || can(Question.mp3Named)
        // The first of the stream's codecs is what sound is converted to.
        addCommonAudio(mp3: mp3)
        if ac3 { addDolby() }
        addOtherAudio(mp3: mp3)
    }

    private mutating func addCommonAudio(mp3: Bool) {
        if can(Question.aac) {
            fileAudio.append("aac")
            tsAudio.append("aac")
            fragmentedAudio.append("aac")
        }
        if mp3 { fileAudio.append("mp3") }
        if kind.safari || mp3 { tsAudio.append("mp3") }
        if can(Question.mp3InHlsOld) || can(Question.mp3InHlsApple) {
            fragmentedAudio.append("mp3")
        }
    }

    private mutating func addDolby() {
        let dolby = eac3 ? ["ac3", "eac3"] : ["ac3"]
        for codec in dolby {
            fileAudio.append(codec)
            if kind.edge { fragmentedAudio.append(codec) }
        }
        if can(Question.ac3InHlsOld) || can(Question.ac3InHlsApple) {
            tsAudio += dolby
            let missing = dolby.filter { !fragmentedAudio.contains($0) }
            fragmentedAudio += missing
        }
    }

    private mutating func addOtherAudio(mp3: Bool) {
        if mp3 && !kind.android
            && (kind.chrome || kind.edge || (kind.firefox && kind.version >= 83))
        {
            fileAudio.append("mp2")
            tsAudio.append("mp2")
            fragmentedAudio.append("mp2")
        }
        if can(Question.dtsMinus) || can(Question.dtsPlus) { fileAudio += ["dca", "dts"] }
        if can(Question.opus) || safariOpus {
            fileAudio.append("opus")
            webmAudio.append("opus")
            fragmentedAudio.append("opus")
        }
        if can(Question.flac) {
            fileAudio.append("flac")
            fragmentedAudio.append("flac")
        }
        if kind.iOS || (kind.mac && kind.safari) || can(Question.alac) {
            fileAudio.append("alac")
            fragmentedAudio.append("alac")
        }
    }

    private mutating func addVideo() {
        addStreamedVideo()
        addFileVideo()
        if !kind.safari && can(Question.vp8) { fileAudio.append("vorbis") }
    }

    /// What the fragmented and MPEG-TS streams may carry, and H.264 in a file.
    private mutating func addStreamedVideo() {
        if av1
            && (kind.safari
                || (!kind.mobile && (kind.edge || kind.firefox || kind.chrome || kind.opera)))
        {
            fragmentedVideo.append("av1")
        }
        if hevc
            && (kind.edge || kind.safari || (kind.chrome && (!kind.android || kind.version >= 105))
                || (kind.opera && !kind.mobile) || (kind.firefox && kind.version >= 134))
        {
            fragmentedVideo.append("hevc")
        }
        if can(Question.h264) {
            mp4Video.append("h264")
            tsVideo.append("h264")
            fragmentedVideo.append("h264")
        }
    }

    private mutating func addFileVideo() {
        // WebM is unreliable on Safari 17 on.
        let webm = !kind.safari || (kind.version >= 15 && kind.version < 17)
        if hevc { mp4Video.append("hevc") }
        if can(Question.vc1) { mp4Video.append("vc1") }
        if can(Question.vp8) { webmVideo.append("vp8") }
        if can(Question.vp9) {
            if !kind.iOS && !(kind.firefox && kind.mac) { mp4Video.append("vp9") }
            if kind.safari || kind.edge || kind.chrome || kind.firefox {
                fragmentedVideo.append("vp9")
            }
            if webm { webmVideo.append("vp9") }
        }
        if av1 {
            mp4Video.append("av1")
            if webm { webmVideo.append("av1") }
        }
    }
}
