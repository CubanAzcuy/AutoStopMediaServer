/// A language the loading text comes in.
public enum Language: Sendable { case english, japanese }

/// The screens a loading screen can be heading to.
public enum Destination: CaseIterable, Sendable {
    case addServer, signInJellyfin, signInPlex, selectServer, selectUser, home, movies, shows,
        details, playback, music, search, settings, loading
}

/// The server whose colour a loading screen takes. A colour itself doesn't belong in state.
public enum LoadingAccent: Equatable, Sendable { case jellyfin, plex }

/// What a screen says while it loads, made by the presenter: where it is heading, the lines it
/// flips through and its accent.
public struct LoadingMessage: Hashable, Sendable {
    public let destination: String
    public let phrases: [String]
    public let accent: LoadingAccent

    public init(destination: String, phrases: [String], accent: LoadingAccent) {
        self.destination = destination
        self.phrases = phrases
        self.accent = accent
    }
}

/// The words loading screens show, one place for them.
public protocol LoadingPhrases: Sendable {
    /// All the loading lines in `language`, in a stable order.
    func phrases(_ language: Language) -> [String]
    /// The name of `destination` in `language`.
    func destination(_ destination: Destination, _ language: Language) -> String
}

extension LoadingPhrases {
    /// The loading words for a screen heading to `destination`. The same input gives the same
    /// message, so states compare equal.
    public func message(
        _ destination: Destination,
        accent: LoadingAccent,
        language: Language = .japanese,
    ) -> LoadingMessage {
        LoadingMessage(
            destination: self.destination(destination, language),
            phrases: phrases(language),
            accent: accent,
        )
    }
}

/// The built-in English and Japanese text.
public struct DefaultLoadingPhrases: LoadingPhrases {
    private static let lines: [(english: String, japanese: String)] = [
        ("Decoding data streams", "データストリームを解読中"),
        ("Initializing optical interfaces", "光学インターフェースを起動中"),
        ("Warming up the projector", "映写機を温めています"),
        ("Recalibrating popcorn sensors", "ポップコーンセンサーを再調整中"),
        ("Improving popcorn reception", "ポップコーンの受け取りを改善する"),
        ("Buffering the multiverse", "マルチバースをバッファ中"),
        ("Aligning subtitle matrices", "字幕マトリクスを調整中"),
        ("Spooling film reels", "フィルムリールを巻いています"),
        ("Dimming the house lights", "客席の照明を落としています"),
        ("Indexing every character arc", "登場人物の成長を索引中"),
        ("Rolling opening credits", "オープニングクレジット上映中"),
        ("Calibrating surround sound", "サラウンドを調整中"),
        ("Defragmenting plot twists", "どんでん返しを最適化中"),
        ("Validating video encodings", "映像エンコードを検証中"),
        ("Transmitting signals from orbit", "軌道上から信号を送信中"),
        ("Rendering alternate endings", "もう一つの結末を描画中"),
        ("Assembling the ensemble cast", "豪華キャストを集合中"),
        ("Locating the remote", "リモコンを捜索中"),
    ]

    public init() {}

    public func phrases(_ language: Language) -> [String] {
        Self.lines.map { language == .english ? $0.english : $0.japanese }
    }

    // swiftlint:disable:next cyclomatic_complexity - a row a case, none left out
    public func destination(_ destination: Destination, _ language: Language) -> String {
        let words: (english: String, japanese: String) =
            switch destination {
                case .addServer: ("Add a server", "サーバーを追加する")
                case .signInJellyfin: ("Jellyfin sign-in", "Jellyfinにサインイン")
                case .signInPlex: ("Plex sign-in", "Plexにサインイン")
                case .selectServer: ("Choose a server", "サーバーを選ぶ")
                case .selectUser: ("Who's watching", "ユーザーを選ぶ")
                case .home: ("Home", "ホーム")
                case .movies: ("Movies", "映画")
                case .shows: ("Shows", "テレビ番組")
                case .details: ("Details", "作品情報")
                case .playback: ("Playback", "再生")
                case .music: ("Music", "音楽")
                case .search: ("Search", "検索")
                case .settings: ("Settings", "設定")
                case .loading: ("Loading", "読み込み中")
            }
        return language == .english ? words.english : words.japanese
    }
}
