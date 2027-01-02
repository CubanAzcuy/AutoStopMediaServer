/// The font files in the repo's `fonts/` folder, which Apple platforms and Linux read; Android
/// downloads its fonts instead. A variable file holds every weight of its family. From
/// github.com/google/fonts, each under the SIL Open Font License (`OFL-*.txt` beside them).
public enum BundledFonts {
    public static let folder = "fonts"

    /// The file of each family, by its name on fonts.google.com.
    public static let files = [
        "Anton": "Anton.ttf",
        "Bebas Neue": "BebasNeue.ttf",
        "Figtree": "Figtree.ttf",
        "Space Grotesk": "SpaceGrotesk.ttf",
        "Unbounded": "Unbounded.ttf",
    ]
}
