import SwiftMultiplatform

/// Google Fonts downloaded while the app runs, by Android's font provider. Until one arrives, and on Apple and Linux, text shows in the
/// default font. Only the families the app's typography uses are here; the others come with Settings, Typography.
public enum GoogleFonts {
    public static let BebasNeue = family("Bebas Neue", .Normal)      // one weight only
    public static let Anton = family("Anton", .Normal)               // one weight only
    public static let Figtree = family("Figtree", .Normal, .Medium, .Bold)
    public static let SpaceGrotesk = family("Space Grotesk", .Normal, .Medium, .SemiBold, .Bold)
    public static let Unbounded = family("Unbounded", .Normal, .Medium, .SemiBold, .Bold)

    /// `name` as on fonts.google.com, in each of `weights` (only weights the family has).
    public static func family(_ name: String, _ weights: FontWeight...) -> FontFamily {
        FontFamily(weights.map { Font(googleFont: GoogleFont(name), weight: $0) })
    }

    /// Extra letter spacing, in em, for fonts that read tight: a font file can't carry spacing.
    public static func letterSpacing(_ font: FontFamily) -> CGFloat {
        font == BebasNeue ? 0.04 : 0
    }
}
