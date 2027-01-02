import CoreBasics

/// The weights the Weight row cycles through. The first keeps each style's own weight.
public let galleryWeightNames = [
    "Default", "Light", "Regular", "Medium", "SemiBold", "Bold", "Black",
]

/// The categories of text, as the app's typography takes them.
public enum TypeCategory: Int, CaseIterable, Equatable, Sendable {
    case title, subtitle, body, buttons, metadata

    public var label: String {
        switch self {
            case .title: "Title"
            case .subtitle: "Subtitle"
            case .body: "Body"
            case .buttons: "Buttons"
            case .metadata: "Metadata"
        }
    }

    /// The name of its argument to `appTypography`.
    public var argument: String { label.lowercased() }
}

/// One category's settings; `font` and `weight` are places in the screen's lists.
public struct TypeStyle: Equatable, Sendable {
    public var font: Int
    public var weight: Int
    public var sizeDelta: Double
    public var letterSpacing: Double
    public var lineHeightDelta: Double

    public init(
        font: Int,
        weight: Int = 0,
        sizeDelta: Double = 0,
        letterSpacing: Double = 0,
        lineHeightDelta: Double = 0,
    ) {
        self.font = font
        self.weight = weight
        self.sizeDelta = sizeDelta
        self.letterSpacing = letterSpacing
        self.lineHeightDelta = lineHeightDelta
    }

    /// One line for the category list: font plus any changes.
    public func summary(fontName: String) -> String {
        var parts = [fontName]
        if weight != 0 { parts.append(galleryWeightNames[weight]) }
        if sizeDelta != 0 { parts.append("\(signedNumber(sizeDelta, decimals: 0))sp") }
        if letterSpacing != 0 { parts.append("\(signedNumber(letterSpacing, decimals: 2))em") }
        if lineHeightDelta != 0 { parts.append("lh \(signedNumber(lineHeightDelta, decimals: 0))") }
        return parts.joined(separator: " · ")
    }

    /// This style as a `TextSpec(...)` call, leaving out defaults.
    public func code(fontCode: String) -> String {
        var parts = [fontCode]
        if weight != 0 {
            parts.append("weight: .\(weight == 2 ? "Normal" : galleryWeightNames[weight])")
        }
        if sizeDelta != 0 { parts.append("sizeDelta: \(formattedNumber(sizeDelta, decimals: 0))") }
        if letterSpacing != 0 {
            parts.append("letterSpacing: \(formattedNumber(letterSpacing, decimals: 2))")
        }
        if lineHeightDelta != 0 {
            parts.append("lineHeightDelta: \(formattedNumber(lineHeightDelta, decimals: 0))")
        }
        return "TextSpec(\(parts.joined(separator: ", ")))"
    }

    public func steppingSize(_ steps: Int) -> TypeStyle {
        var next = self
        next.sizeDelta = min(max(sizeDelta + Double(steps), -12), 24)
        return next
    }

    public func steppingWeight(_ steps: Int) -> TypeStyle {
        var next = self
        let count = galleryWeightNames.count
        next.weight = ((weight + steps) % count + count) % count
        return next
    }

    /// In hundredths of an em.
    public func steppingSpacing(_ steps: Int) -> TypeStyle {
        var next = self
        next.letterSpacing = min(
            max(((letterSpacing * 100).rounded() + Double(steps)) / 100, -0.1),
            0.3,
        )
        return next
    }

    public func steppingLineHeight(_ steps: Int) -> TypeStyle {
        var next = self
        next.lineHeightDelta = min(max(lineHeightDelta + Double(steps), -12), 24)
        return next
    }

    public func withFont(_ font: Int) -> TypeStyle {
        var next = self
        next.font = font
        return next
    }
}

public func formattedNumber(_ value: Double, decimals: Int) -> String {
    fixedNumberText(value, decimals: decimals)
}

public func signedNumber(_ value: Double, decimals: Int) -> String {
    (value > 0 ? "+" : "") + formattedNumber(value, decimals: decimals)
}
