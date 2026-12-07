package gives.robert.lgtv.ui

import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.googlefonts.Font
import androidx.compose.ui.text.googlefonts.GoogleFont
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.em

/**
 * Google Fonts downloaded at runtime from Google Play Services, so nothing is bundled in the APK.
 * The first use fetches the font (needs a network); until it arrives, text shows in the default
 * font, then swaps. Devices without Play Services keep the default font. Previews and screenshot
 * tests have no Play Services, so they show the default font too.
 */
object GoogleFonts {
    private val provider = GoogleFont.Provider(
        providerAuthority = "com.google.android.gms.fonts",
        providerPackage = "com.google.android.gms",
        certificates = R.array.com_google_android_gms_fonts_certs,
    )

    private val Regular = FontWeight.Normal
    private val Medium = FontWeight.Medium
    private val Bold = FontWeight.Bold

    val Spectral = family("Spectral", Regular, Medium, Bold)
    val Orbitron = family("Orbitron", Regular, Medium, Bold)
    val BebasNeue = family("Bebas Neue", Regular) // one weight only
    val Figtree = family("Figtree", Regular, Medium, Bold)
    val NotoSans = family("Noto Sans", Regular, Medium, Bold)
    val SpaceGrotesk = family("Space Grotesk", Regular, Medium, FontWeight.SemiBold, Bold)
    val Unbounded = family("Unbounded", Regular, Medium, FontWeight.SemiBold, Bold)
    val BowlbyOneSC = family("Bowlby One SC", Regular) // one weight only
    val Manrope = family("Manrope", Regular, Medium, Bold)
    val Roboto = family("Roboto", Regular, Medium, Bold)
    val Archivo = family("Archivo", Regular, Medium, Bold)
    val RobotoSlab = family("Roboto Slab", FontWeight.Thin, Regular, Medium, Bold)

    // Heavy display faces, between Bebas Neue and Bowlby One SC. The first three come in one weight only.
    val AlfaSlabOne = family("Alfa Slab One", Regular)
    val Anton = family("Anton", Regular)
    val PaytoneOne = family("Paytone One", Regular)

    /** Passion One in its Black weight only, so every style renders Black. */
    val PassionOneBlack = family("Passion One", FontWeight.Black)

    val SchibstedGrotesk = family("Schibsted Grotesk", Regular, Medium, Bold)
    val PassionOne = family("Passion One", Regular, Bold, FontWeight.Black) // 400, 700, 900
    val Righteous = family("Righteous", Regular) // one weight only
    val Oswald = family("Oswald", Regular, Medium, Bold)
    val ArchivoBlack = family("Archivo Black", Regular) // one weight only
    val Syne = family("Syne", Regular, Medium, Bold)
    val TenorSans = family("Tenor Sans", Regular) // one weight only

    /** Roboto Slab Thin only, as in the app's res/font/roboto_slab_thin.xml. */
    val RobotoSlabThin = family("Roboto Slab", FontWeight.Thin)

    /** Every family above, with its name, in the order given. */
    val all: List<Pair<String, FontFamily>> = listOf(
        "Spectral" to Spectral,
        "Orbitron" to Orbitron,
        "Bebas Neue" to BebasNeue,
        "Figtree" to Figtree,
        "Noto Sans" to NotoSans,
        "Space Grotesk" to SpaceGrotesk,
        "Unbounded" to Unbounded,
        "Bowlby One SC" to BowlbyOneSC,
        "Manrope" to Manrope,
        "Roboto" to Roboto,
        "Archivo" to Archivo,
        "Roboto Slab" to RobotoSlab,
        "Roboto Slab Thin" to RobotoSlabThin,
        "Alfa Slab One" to AlfaSlabOne,
        "Schibsted Grotesk" to SchibstedGrotesk,
        "Passion One" to PassionOne,
        "Righteous" to Righteous,
        "Oswald" to Oswald,
        "Archivo Black" to ArchivoBlack,
        "Syne" to Syne,
        "Tenor Sans" to TenorSans,
        "Anton" to Anton,
        "Paytone One" to PaytoneOne,
        "Passion One Black" to PassionOneBlack,
    )

    /**
     * Extra letter spacing for fonts that read tight on a TV, applied wherever the font is used
     * (see [appTypography]). A font file can't carry spacing, so it lives here.
     */
    private val extraSpacing: Map<FontFamily, TextUnit> = mapOf(
        BebasNeue to 0.04.em,
    )

    /** [name] as on fonts.google.com, in each of [weights] (only weights the family has). */
    fun family(name: String, vararg weights: FontWeight): FontFamily =
        FontFamily(weights.map { Font(googleFont = GoogleFont(name), fontProvider = provider, weight = it) })

    /** The extra letter spacing for [family], or null for none. */
    fun letterSpacing(family: FontFamily): TextUnit? = extraSpacing[family]
}
