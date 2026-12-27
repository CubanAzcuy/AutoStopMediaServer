import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// How one category of text looks. Everything but `font` adjusts the category's styles: `weight` nil keeps each style's own, `sizeDelta` is
/// sp added to every size, `letterSpacing` extra em on top of the font's own, `lineHeightDelta` sp added to every line height.
public struct TextSpec: Equatable {
    public var font: FontFamily
    public var weight: FontWeight?
    public var sizeDelta: CGFloat
    public var letterSpacing: CGFloat
    public var lineHeightDelta: CGFloat

    public init(_ font: FontFamily, weight: FontWeight? = nil, sizeDelta: CGFloat = 0, letterSpacing: CGFloat = 0, lineHeightDelta: CGFloat = 0) {
        self.font = font
        self.weight = weight
        self.sizeDelta = sizeDelta
        self.letterSpacing = letterSpacing
        self.lineHeightDelta = lineHeightDelta
    }
}

/// The app's fonts, one per category.
public enum AppTextStyles {
    public static let title = TextSpec(GoogleFonts.BebasNeue, letterSpacing: 0.03)
    public static let subtitle = TextSpec(GoogleFonts.Anton, weight: .Normal, letterSpacing: 0.05)
    public static let body = TextSpec(GoogleFonts.Figtree)
    public static let buttons = TextSpec(GoogleFonts.SpaceGrotesk, weight: .SemiBold)
    public static let metadata = TextSpec(GoogleFonts.Unbounded, weight: .SemiBold)
}

/// The app's text styles:
///
/// | Category | Styles                      | Used by                                   |
/// |----------|-----------------------------|-------------------------------------------|
/// | title    | display, headline           | screen titles, show names                 |
/// | subtitle | titleLarge, Medium, Small   | section headings                          |
/// | body     | bodyLarge, bodyMedium       | synopsis, paragraphs, text fields         |
/// | buttons  | labelLarge, labelMedium     | glass buttons, toggle tabs                |
/// | metadata | labelSmall, bodySmall       | badges, captions, secondary lines         |
public struct AppTypography: Equatable {
    public var displayLarge, displayMedium, displaySmall, headlineLarge, headlineMedium, headlineSmall, titleLarge, titleMedium, titleSmall,
        bodyLarge, bodyMedium, bodySmall, labelLarge, labelMedium, labelSmall: TextStyle
}

/// TV sizes on a television; about 0.6 of them, but never under the platforms' usual sizes, elsewhere.
public func appTypography(device: DeviceKind,
                          title: TextSpec = AppTextStyles.title,
                          subtitle: TextSpec = AppTextStyles.subtitle,
                          body: TextSpec = AppTextStyles.body,
                          buttons: TextSpec = AppTextStyles.buttons,
                          metadata: TextSpec = AppTextStyles.metadata) -> AppTypography {
    let specs = TextSpecs(title: title, subtitle: subtitle, body: body, buttons: buttons, metadata: metadata)
    return AppTypography(displayLarge: specs.style(.displayLarge, device), displayMedium: specs.style(.displayMedium, device),
                         displaySmall: specs.style(.displaySmall, device), headlineLarge: specs.style(.headlineLarge, device),
                         headlineMedium: specs.style(.headlineMedium, device), headlineSmall: specs.style(.headlineSmall, device),
                         titleLarge: specs.style(.titleLarge, device), titleMedium: specs.style(.titleMedium, device),
                         titleSmall: specs.style(.titleSmall, device), bodyLarge: specs.style(.bodyLarge, device),
                         bodyMedium: specs.style(.bodyMedium, device), bodySmall: specs.style(.bodySmall, device),
                         labelLarge: specs.style(.labelLarge, device), labelMedium: specs.style(.labelMedium, device),
                         labelSmall: specs.style(.labelSmall, device))
}

private struct TextSpecs {
    let title: TextSpec
    let subtitle: TextSpec
    let body: TextSpec
    let buttons: TextSpec
    let metadata: TextSpec

    func spec(_ category: TextCategory) -> TextSpec {
        switch category {
        case .title: title
        case .subtitle: subtitle
        case .body: body
        case .buttons: buttons
        case .metadata: metadata
        }
    }

    func style(_ role: TextRole, _ device: DeviceKind) -> TextStyle {
        let spec = spec(role.category)
        let metrics = role.metrics(for: device)
        let extra = GoogleFonts.letterSpacing(spec.font) + spec.letterSpacing
        return TextStyle(fontSize: .sp(max(CGFloat(metrics.size) + spec.sizeDelta, 6)),
                         fontWeight: spec.weight ?? FontWeight(metrics.weight),
                         fontFamily: spec.font,
                         letterSpacing: extra != 0 ? .em(extra) : .sp(CGFloat(metrics.letterSpacing)),
                         lineHeight: .sp(max(CGFloat(metrics.lineHeight) + spec.sizeDelta + spec.lineHeightDelta, 6)))
    }
}

public let LocalAppTypography = compositionLocalOf { appTypography(device: .phone) }
