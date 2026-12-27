import SwiftMultiplatform

/// Google Fonts. On Android they are downloaded while the app runs, by its font provider; until one arrives text shows in the default
/// font. Apple platforms and Linux read the files in the repo's `fonts/` folder (`BundledFonts`). The typography uses five, and only
/// those are bundled; the others are for Settings, Typography, and show in the default font there.
public enum GoogleFonts {
    public static let Spectral = family("Spectral", .Normal, .Medium, .Bold)
    public static let Orbitron = family("Orbitron", .Normal, .Medium, .Bold)
    public static let BebasNeue = family("Bebas Neue", .Normal)      // one weight only
    public static let Figtree = family("Figtree", .Normal, .Medium, .Bold)
    public static let NotoSans = family("Noto Sans", .Normal, .Medium, .Bold)
    public static let SpaceGrotesk = family("Space Grotesk", .Normal, .Medium, .SemiBold, .Bold)
    public static let Unbounded = family("Unbounded", .Normal, .Medium, .SemiBold, .Bold)
    public static let BowlbyOneSC = family("Bowlby One SC", .Normal)     // one weight only
    public static let Manrope = family("Manrope", .Normal, .Medium, .Bold)
    public static let Roboto = family("Roboto", .Normal, .Medium, .Bold)
    public static let Archivo = family("Archivo", .Normal, .Medium, .Bold)
    public static let RobotoSlab = family("Roboto Slab", .Thin, .Normal, .Medium, .Bold)

    // Heavy display faces, between Bebas Neue and Bowlby One SC. The first three come in one weight only.
    public static let AlfaSlabOne = family("Alfa Slab One", .Normal)
    public static let Anton = family("Anton", .Normal)
    public static let PaytoneOne = family("Paytone One", .Normal)

    /// Passion One in its Black weight only, so every style renders Black.
    public static let PassionOneBlack = family("Passion One", .Black)

    public static let SchibstedGrotesk = family("Schibsted Grotesk", .Normal, .Medium, .Bold)
    public static let PassionOne = family("Passion One", .Normal, .Bold, .Black)     // 400, 700, 900
    public static let Righteous = family("Righteous", .Normal)          // one weight only
    public static let Oswald = family("Oswald", .Normal, .Medium, .Bold)
    public static let ArchivoBlack = family("Archivo Black", .Normal)   // one weight only
    public static let Syne = family("Syne", .Normal, .Medium, .Bold)
    public static let TenorSans = family("Tenor Sans", .Normal)         // one weight only

    /// Roboto Slab Thin only, as in the Kotlin app's res/font/roboto_slab_thin.xml.
    public static let RobotoSlabThin = family("Roboto Slab", .Thin)

    /// Every family above, with its name, in the order given.
    public static let all: [(name: String, family: FontFamily)] = [
        ("Spectral", Spectral),
        ("Orbitron", Orbitron),
        ("Bebas Neue", BebasNeue),
        ("Figtree", Figtree),
        ("Noto Sans", NotoSans),
        ("Space Grotesk", SpaceGrotesk),
        ("Unbounded", Unbounded),
        ("Bowlby One SC", BowlbyOneSC),
        ("Manrope", Manrope),
        ("Roboto", Roboto),
        ("Archivo", Archivo),
        ("Roboto Slab", RobotoSlab),
        ("Roboto Slab Thin", RobotoSlabThin),
        ("Alfa Slab One", AlfaSlabOne),
        ("Schibsted Grotesk", SchibstedGrotesk),
        ("Passion One", PassionOne),
        ("Righteous", Righteous),
        ("Oswald", Oswald),
        ("Archivo Black", ArchivoBlack),
        ("Syne", Syne),
        ("Tenor Sans", TenorSans),
        ("Anton", Anton),
        ("Paytone One", PaytoneOne),
        ("Passion One Black", PassionOneBlack),
    ]

    /// `name` as on fonts.google.com, in each of `weights` (only weights the family has).
    public static func family(_ name: String, _ weights: FontWeight...) -> FontFamily {
        platformFontFamily(name, weights)
    }

    /// `name` from Android's font provider, the default font where there is none.
    static func downloaded(_ name: String, _ weights: [FontWeight]) -> FontFamily {
        FontFamily(weights.map { Font(googleFont: GoogleFont(name), weight: $0) })
    }

    /// Extra letter spacing, in em, for fonts that read tight: a font file can't carry spacing.
    public static func letterSpacing(_ font: FontFamily) -> CGFloat {
        font == BebasNeue ? 0.04 : 0
    }
}
