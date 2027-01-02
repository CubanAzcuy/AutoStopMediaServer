/// What only the browser knows: what it says it is, and which of `questions` it answers yes to. The
/// page asks; what is made of the answers is `browserProfile`'s business, so that it can be tested
/// without a browser.
public struct JellyfinBrowser: Equatable, Sendable {
    /// `navigator.userAgent`.
    public var userAgent: String
    /// `navigator.maxTouchPoints`: an iPad calls itself a Mac.
    public var touchPoints: Int
    /// The `questions` for which a video element's `canPlayType` says "probably" or "maybe".
    public var plays: Set<String>
    /// The sound output's channels (`AudioContext.destination.maxChannelCount`); 0 when it can't be
    /// asked.
    public var speakers: Int

    public init(userAgent: String, touchPoints: Int = 0, plays: Set<String>, speakers: Int) {
        self.userAgent = userAgent
        self.touchPoints = touchPoints
        self.plays = plays
        self.speakers = speakers
    }

    /// The name servers know it by ("Chrome").
    public var name: String {
        let kind = BrowserKind(userAgent: userAgent, touchPoints: touchPoints)
        if kind.edge { return "Microsoft Edge" }
        if kind.opera { return "Opera" }
        if kind.firefox { return "Firefox" }
        return kind.safari ? "Safari" : "Chrome"
    }

    /// Everything `browserProfile` asks, as jellyfin-web 10.11.0 words it
    /// (`browserDeviceProfile.js`).
    public static let questions: [String] = [
        [
            Question.h264, Question.h264Level51, Question.h264Level52, Question.h264High10,
            Question.heAac, Question.aac,
        ],
        [
            Question.mp3In4D, Question.mp3In6B, Question.mp3Named, Question.ac3, Question.eac3,
            Question.opus, Question.opusInCaf,
        ],
        [
            Question.flac, Question.alac, Question.dtsMinus, Question.dtsPlus, Question.vc1,
            Question.vp8, Question.vp9,
        ],
        [
            Question.mkv, Question.mkvShort, Question.hlsOld, Question.hlsApple,
            Question.ac3InHlsOld, Question.ac3InHlsApple,
        ],
        [
            Question.mp3InHlsOld, Question.mp3InHlsApple, Question.dolbyVision5,
            Question.dolbyVision8, Question.dolbyVisionAv1,
        ],
        Question.hevc, Question.hevcMain41, Question.av1,
        Question.hevcMain10Levels.flatMap { $0.types }, Question.av1Levels.flatMap { $0.types },
    ]
    .flatMap { $0 }
}

/// The strings given to `canPlayType`.
enum Question {
    static let h264 = mp4("avc1.42E01E, mp4a.40.2")
    static let h264Level51 = mp4("avc1.640833")
    static let h264Level52 = mp4("avc1.640834")
    static let h264High10 = mp4("avc1.6e0033")
    static let aac = mp4("avc1.640029, mp4a.40.2")
    static let heAac = mp4("avc1.640029, mp4a.40.5")
    static let mp3In4D = mp4("avc1.640029, mp4a.69")
    static let mp3In6B = mp4("avc1.640029, mp4a.6B")
    static let mp3Named = mp4("avc1.640029, mp3")
    static let ac3 = "audio/mp4; codecs=\"ac-3\""
    static let eac3 = "audio/mp4; codecs=\"ec-3\""
    static let opus = "audio/ogg; codecs=\"opus\""
    static let opusInCaf = "audio/x-caf; codecs=\"opus\""
    static let flac = "audio/flac"
    static let alac = "audio/alac"
    static let dtsMinus = mp4("dts-")
    static let dtsPlus = mp4("dts+")
    static let vc1 = mp4("vc-1")
    static let vp8 = "video/webm; codecs=\"vp8\""
    static let vp9 = "video/webm; codecs=\"vp9\""
    static let mkv = "video/x-matroska"
    static let mkvShort = "video/mkv"
    static let hlsOld = "application/x-mpegURL"
    static let hlsApple = "application/vnd.apple.mpegURL"
    static let ac3InHlsOld = "application/x-mpegurl; codecs=\"avc1.42E01E, ac-3\""
    static let ac3InHlsApple = "application/vnd.apple.mpegURL; codecs=\"avc1.42E01E, ac-3\""
    static let mp3InHlsOld = "application/x-mpegurl; codecs=\"avc1.64001E, mp4a.40.34\""
    static let mp3InHlsApple = "application/vnd.apple.mpegURL; codecs=\"avc1.64001E, mp4a.40.34\""
    static let dolbyVision5 = mp4("dvh1.05.06")
    static let dolbyVision8 = mp4("dvh1.08.06")
    static let dolbyVisionAv1 = mp4("dav1.10.06")
    /// HEVC main, level 4.0: any of them.
    static let hevc = ["hvc1.1.L120", "hev1.1.L120", "hvc1.1.0.L120", "hev1.1.0.L120"].map(mp4)
    static let hevcMain41 = ["hvc1.1.4.L123", "hev1.1.4.L123"].map(mp4)
    /// HEVC main 10 by level, lowest first: either name.
    static let hevcMain10Levels = [123, 153, 183]
        .map { level in
            (level: level, types: [mp4("hvc1.2.4.L\(level)"), mp4("hev1.2.4.L\(level)")])
        }
    /// AV1 main, level 5.3: both.
    static let av1 = [mp4("av01.0.15M.08"), mp4("av01.0.15M.10")]
    static let av1Levels = [16, 17, 18, 19]
        .map { level in
            (level: level, types: [mp4("av01.0.\(level)M.08"), mp4("av01.0.\(level)M.10")])
        }

    static func mp4(_ codecs: String) -> String { "video/mp4; codecs=\"\(codecs)\"" }
}

/// Which browser it is, as jellyfin-web's `browser.js` tells them apart.
struct BrowserKind: Equatable, Sendable {
    var iOS = false
    var mac = false
    var android = false
    var windows = false
    var mobile = false
    var edge = false
    var opera = false
    var firefox = false
    var chrome = false
    var safari = false
    var version = 0

    init(userAgent: String, touchPoints: Int) {
        let words = userAgent.split { $0 == " " || $0 == ";" || $0 == "(" || $0 == ")" }
            .map(String.init)
        iOS =
            words.contains { $0 == "iPad" || $0 == "iPhone" || $0 == "iPod" }
            || words.contains("Macintosh") && touchPoints > 1
        mac = words.contains("Mac") || words.contains("Macintosh")
        android = words.contains("Android")
        windows = words.contains("Windows")
        mobile = iOS || android || words.contains { $0.hasPrefix("Mobi") }
        let edgeVersion =
            Self.version(of: "Edg", in: words) ?? Self.version(of: "EdgA", in: words)
        let operaVersion = Self.version(of: "OPR", in: words)
        let firefoxVersion = Self.version(of: "Firefox", in: words)
        let chromeVersion = Self.version(of: "Chrome", in: words)
        edge = edgeVersion != nil
        opera = operaVersion != nil
        firefox = firefoxVersion != nil
        chrome = chromeVersion != nil && !edge && !opera
        safari =
            !edge && !opera && !firefox && !chrome
            && words.contains { $0.hasPrefix("AppleWebKit/") }
        version =
            edgeVersion ?? operaVersion ?? firefoxVersion ?? chromeVersion ?? Self.version(
                of: "Version",
                in: words,
            ) ?? 0
    }

    private static func version(of name: String, in words: [String]) -> Int? {
        words.first { $0.hasPrefix(name + "/") }
            .map { Int($0.dropFirst(name.count + 1).prefix { $0.isNumber }) ?? 0 }
    }
}
