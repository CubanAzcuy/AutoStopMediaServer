// The departure board's words, sizes and flips. CoreUI draws it.

/// How the board draws its changing text: orange and red LED dot-matrix letters on a black panel,
/// or off-white letters on dark split-flap tiles, like the old flip boards.
public enum BoardStyle: CaseIterable, Equatable, Sendable {
    case led, flap

    /// What it is saved as.
    public var code: String {
        switch self {
            case .led: "led"
            case .flap: "flip"
        }
    }

    /// The saved `code`'s style; flip when nothing (or something unknown) is saved.
    public static func from(code: String?) -> BoardStyle {
        BoardStyle.allCases.first { $0.code == code } ?? .flap
    }
}

/// The board's outer frame: light grey, like the watch, or translucent glass over whatever is
/// behind it.
public enum BoardFrame: Equatable, Sendable { case solid, glass }

/// How the platform number ("1") is drawn, in the accent colour.
public enum BadgeStyle: Equatable, Sendable { case filled, outline, plain }

/// The board's fixed words in one language, and whether the text needs `wideCells` (full-width
/// tiles for Japanese).
public struct BoardText: Equatable, Sendable {
    public static let japanese = BoardText(
        header: "発車ごあんない",
        destinationLabel: "行先:",
        wideCells: true,
    )
    public static let english = BoardText(
        header: "Departures",
        destinationLabel: "To:",
        wideCells: false,
    )

    public let header: String
    public let destinationLabel: String
    public let wideCells: Bool

    public init(header: String, destinationLabel: String, wideCells: Bool) {
        self.header = header
        self.destinationLabel = destinationLabel
        self.wideCells = wideCells
    }
}

/// How big a board may get: a cap on its width. It scales from its width and never grows past the
/// cap.
public enum BoardSize: Equatable, Sendable {
    case small, medium, large, fill

    public var maxWidth: Double? {
        switch self {
            case .small: 420
            case .medium: 560
            case .large: BoardLayout.designWidth
            case .fill: nil
        }
    }
}

/// How the board's tiles fit a width. Everything is sized in design units: 1 unit is 1 dp at the
/// design width.
public struct BoardLayout: Equatable, Sendable {
    public static let designWidth = 760.0

    /// Board dp for one design unit.
    public let scale: Double
    /// The board, trimmed to a whole number of tiles, so no sliver of empty panel is left at the
    /// end of a row.
    public let width: Double
    /// Tiles on the message's row.
    public let rowCells: Int
    /// What's left of the first row after the label.
    public let destinationCells: Int

    /// `fontScale`: the system's text size; `labelCells`: the characters of the destination's
    /// label.
    public init(
        width available: Double,
        style: BoardStyle,
        wideCells: Bool,
        labelCells: Int,
        fontScale: Double = 1,
    ) {
        let scale = available / Self.designWidth
        let led = style == .led
        // LED rows have no gap between cells.
        let gap = led ? 0 : 3 * scale
        let pitch =
            Self.cellWidth(letterSize: 30 * scale * fontScale, led: led, wide: wideCells) + gap
        let rowSpace = available - 22 * scale * 2 - 16 * scale * 2 + gap
        let cells = pitch > 0 ? Int((rowSpace / pitch).rounded(.down)) : 0
        self.scale = scale
        width = available - (rowSpace - pitch * Double(cells))
        rowCells = max(cells, 1)
        destinationCells =
            pitch > 0
            ? max(Int((pitch * Double(cells - labelCells) - 3 * scale + gap + 0.5) / pitch), 1) : 1
    }

    /// How wide one tile is for letters `letterSize` tall: every tile the same, like a real board's
    /// even tiles. Full width for Japanese, narrower for Latin letters; LED dots sit a little
    /// tighter.
    public static func cellWidth(letterSize: Double, led: Bool, wide: Bool) -> Double {
        if wide { return letterSize * (led ? 1.02 : 1.12) }
        return letterSize * (led ? 0.6 : 0.72)
    }
}

/// How the flaps turn when the text changes.
public enum Flaps {
    public static let kana = Array("アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン駅線発車番")
    public static let latin = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    /// Random characters shown before the new one.
    public static let spins = 2
    /// Each flap folds shut, then opens.
    public static let closeMillis = 55
    public static let openMillis = 70
    /// Between one cell's start and the next, left to right.
    public static let staggerMillis = 45
    /// How long each loading line shows.
    public static let phraseMillis = 2_800

    /// The `count` characters of a row: the text's, cut off or with blanks after its end.
    public static func cells(_ text: String, count: Int) -> [Character] {
        let characters = Array(text.prefix(max(count, 0)))
        return characters + Array(repeating: " ", count: max(count, 0) - characters.count)
    }

    /// What the random characters between `from` and `to` are drawn from: kana when either is
    /// Japanese.
    public static func pool(from: Character, to: Character) -> [Character] {
        let japanese = [from, to].contains { ($0.unicodeScalars.first?.value ?? 0) >= 0x2E80 }
        return japanese ? kana : latin
    }

    /// What a cell shows, flip after flip, on its way from `from` to `to`; nothing when it doesn't
    /// change. `pick` chooses one of so many.
    public static func sequence(
        from: Character,
        to: Character,
        pick: (Int) -> Int = { Int.random(in: 0..<$0) },
    ) -> [Character] {
        if from == to { return [] }
        let pool = pool(from: from, to: to)
        return (0..<spins).map { _ in pool[pick(pool.count)] } + [to]
    }

    /// How long after the text changes the cell at `index` has landed.
    public static func landingMillis(cell index: Int) -> Int {
        index * staggerMillis + (spins + 1) * (closeMillis + openMillis)
    }
}
