/// The text styles, by the names TV Material gives them.
public enum TextRole: CaseIterable, Sendable {
    case displayLarge, displayMedium, displaySmall, headlineLarge, headlineMedium, headlineSmall,
        titleLarge, titleMedium, titleSmall,
        bodyLarge, bodyMedium, bodySmall, labelLarge, labelMedium, labelSmall
}

/// The job a text does. Each has its own font.
public enum TextCategory: Sendable { case title, subtitle, body, buttons, metadata }

/// One text style's numbers, in sp.
public struct TextMetrics: Equatable, Sendable {
    public let size: Double
    public let lineHeight: Double
    public let letterSpacing: Double
    public let weight: Int

    public init(size: Double, lineHeight: Double, letterSpacing: Double, weight: Int) {
        self.size = size
        self.lineHeight = lineHeight
        self.letterSpacing = letterSpacing
        self.weight = weight
    }
}

extension TextRole {
    /// How much of the TV's size a phone and a desk take.
    public static let handScale = 0.6
    /// The Kotlin app takes this many sp off every TV Material size.
    private static let shrink = 1.0

    public var category: TextCategory {
        switch self {
            case .displayLarge, .displayMedium, .displaySmall, .headlineLarge, .headlineMedium,
                .headlineSmall:
                .title
            case .titleLarge, .titleMedium, .titleSmall: .subtitle
            case .bodyLarge, .bodyMedium: .body
            case .labelLarge, .labelMedium: .buttons
            case .labelSmall, .bodySmall: .metadata
        }
    }

    /// TV Material's own numbers.
    private var material: TextMetrics {
        switch self {
            case .displayLarge:
                TextMetrics(size: 57, lineHeight: 64, letterSpacing: -0.2, weight: 400)
            case .displayMedium:
                TextMetrics(size: 45, lineHeight: 52, letterSpacing: 0, weight: 400)
            case .displaySmall:
                TextMetrics(size: 36, lineHeight: 44, letterSpacing: 0, weight: 400)
            case .headlineLarge:
                TextMetrics(size: 32, lineHeight: 40, letterSpacing: 0, weight: 400)
            case .headlineMedium:
                TextMetrics(size: 28, lineHeight: 36, letterSpacing: 0, weight: 400)
            case .headlineSmall:
                TextMetrics(size: 24, lineHeight: 32, letterSpacing: 0, weight: 400)
            case .titleLarge: TextMetrics(size: 22, lineHeight: 28, letterSpacing: 0, weight: 400)
            case .titleMedium:
                TextMetrics(size: 16, lineHeight: 24, letterSpacing: 0.2, weight: 500)
            case .titleSmall:
                TextMetrics(size: 14, lineHeight: 20, letterSpacing: 0.1, weight: 500)
            case .bodyLarge: TextMetrics(size: 16, lineHeight: 24, letterSpacing: 0.5, weight: 400)
            case .bodyMedium:
                TextMetrics(size: 14, lineHeight: 20, letterSpacing: 0.2, weight: 400)
            case .bodySmall: TextMetrics(size: 12, lineHeight: 16, letterSpacing: 0.2, weight: 400)
            case .labelLarge:
                TextMetrics(size: 14, lineHeight: 20, letterSpacing: 0.1, weight: 500)
            case .labelMedium:
                TextMetrics(size: 12, lineHeight: 16, letterSpacing: 0.5, weight: 500)
            case .labelSmall:
                TextMetrics(size: 11, lineHeight: 16, letterSpacing: 0.5, weight: 500)
        }
    }

    /// The smallest size at arm's length: the platforms' usual sizes. 0.6 of the TV's alone would
    /// make body text 8 to 9 sp.
    private var handFloor: Double {
        switch self {
            case .displayLarge: 34
            case .displayMedium: 28
            case .displaySmall: 24
            case .headlineLarge: 24
            case .headlineMedium: 22
            case .headlineSmall: 20
            case .titleLarge: 18
            case .titleMedium: 16
            case .titleSmall: 14
            case .bodyLarge: 16
            case .bodyMedium: 14
            case .labelLarge: 14
            case .bodySmall, .labelMedium: 12
            case .labelSmall: 11
        }
    }

    public func metrics(for device: DeviceKind) -> TextMetrics {
        let base = material
        let television = base.size - Self.shrink
        if device == .tv {
            return TextMetrics(
                size: television,
                lineHeight: base.lineHeight,
                letterSpacing: base.letterSpacing,
                weight: base.weight,
            )
        }
        let size = max((television * Self.handScale).rounded(), handFloor)
        let lineHeight = (size * base.lineHeight / base.size).rounded()
        return TextMetrics(
            size: size,
            lineHeight: lineHeight,
            letterSpacing: base.letterSpacing,
            weight: base.weight,
        )
    }
}
