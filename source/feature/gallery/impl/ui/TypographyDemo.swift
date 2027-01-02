import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The weights in the order of `galleryWeightNames`. Nil keeps each style's own weight.
private let fontWeights: [FontWeight?] = [nil, .Light, .Normal, .Medium, .SemiBold, .Bold, .Black]

/// The level of the menu.
enum TypeEditing: Equatable {
    case menu, all
    case category(TypeCategory)
}

/// What the playground has been set to.
struct TypographyState: DemoState {
    /// One per category, in order.
    var styles: [TypeStyle]
    var editing = TypeEditing.menu
    var lastRow = 0
    /// A font being previewed (focused in the list, not picked yet).
    var preview: Int?

    /// What the sample shows: the picks, with the previewed font swapped in.
    func shown(_ category: TypeCategory) -> TypeStyle {
        let style = styles[category.rawValue]
        if let preview, editing == .all || editing == .category(category) {
            return style.withFont(preview)
        }
        return style
    }

    func changing(_ category: TypeCategory, to style: TypeStyle) -> TypographyState {
        var next = self
        next.styles[category.rawValue] = style
        return next
    }

    /// With `category`'s style made into what `step` says.
    func stepping(_ category: TypeCategory, _ step: (TypeStyle) -> TypeStyle) -> TypographyState {
        changing(category, to: step(styles[category.rawValue]))
    }

    func pickingEverywhere(font: Int) -> TypographyState {
        var next = self
        next.styles = styles.map { $0.withFont(font) }
        return next
    }

    func opening(row: Int) -> TypographyState {
        var next = self
        next.lastRow = row
        next.preview = nil
        next.editing = row == 0 ? .all : .category(TypeCategory.allCases[row - 1])
        return next
    }

    func closing() -> TypographyState {
        var next = self
        next.editing = .menu
        next.preview = nil
        return next
    }
}

/// The screen starts from the app's own styles (`AppTextStyles`).
private func startingStyles() -> [TypeStyle] {
    let specs = [
        AppTextStyles.title, AppTextStyles.subtitle, AppTextStyles.body, AppTextStyles.buttons,
        AppTextStyles.metadata,
    ]
    return specs.map { spec in
        TypeStyle(
            font: max(fontChoices.firstIndex { $0.family == spec.font } ?? 0, 0),
            weight: max(fontWeights.firstIndex { $0 == spec.weight } ?? 0, 0),
            sizeDelta: Double(spec.sizeDelta),
            letterSpacing: Double(spec.letterSpacing),
            lineHeightDelta: Double(spec.lineHeightDelta),
        )
    }
}

private func textSpec(_ style: TypeStyle) -> TextSpec {
    TextSpec(
        fontChoices[style.font].family,
        weight: fontWeights[style.weight],
        sizeDelta: CGFloat(style.sizeDelta),
        letterSpacing: CGFloat(style.letterSpacing),
        lineHeightDelta: CGFloat(style.lineHeightDelta),
    )
}

/// Typography playground with a two-level menu and a live sample.
///
/// Level 1 lists All and the five categories with their current settings; OK opens one. Level 2 has
/// the category's size, weight, letter spacing and line height (LEFT/RIGHT change them), then its
/// font list (focus previews a font, OK picks it). BACK returns to level 1. "All" sets one font for
/// every category. The code for the result is shown under the sample.
///
/// `TypographyBody` is the one for the form now (the general one beside this file, the phone's in
/// the folder `phone`; the build writes the chooser).
@Composable
func TypographyDemo(onBack: @escaping () -> Void) {
    let state = remember { mutableStateOf(TypographyState(styles: startingStyles())) }
    BackHandler(enabled: state.value.editing != .menu) { state.value = state.value.closing() }
    GeometricBackground(modifier: underPlatformTopBar()) { hazeState in
        TypographyBody(
            state: state.value,
            update: { change in state.value = change(state.value) },
            hazeState: hazeState,
            onBack: onBack,
        )
    }
}

/// The sample in the picked styles, and the code that would set them.
@Composable
func TypeResult(state: TypographyState, hazeState: HazeState) {
    let typography = appTypography(
        device: LocalDeviceKind.current,
        title: textSpec(state.shown(.title)),
        subtitle: textSpec(state.shown(.subtitle)),
        body: textSpec(state.shown(.body)),
        buttons: textSpec(state.shown(.buttons)),
        metadata: textSpec(state.shown(.metadata)),
    )
    let code = TypeCategory.allCases
        .map { category in
            let style = state.styles[category.rawValue]
            let value =
                "    \(category.argument): \(style.code(fontCode: fontChoices[style.font].code)),\n"
            return value
        }
        .joined()
    Column(Modifier.empty.fillMaxWidth(), spacing: 16) {
        CompositionLocalProvider(LocalAppTypography.provides(typography)) {
            TypeSample(hazeState: hazeState)
        }
        BasicText(
            "appTypography(\n" + code + ")",
            style: TextStyle(
                color: LocalGlassColors.current.onGlass.copy(alpha: 0.7),
                fontSize: .sp(10),
                fontFamily: .Monospace,
            ),
        )
    }
}

/// A slice of a real screen: one line per category, then buttons.
@Composable
private func TypeSample(hazeState: HazeState) {
    let color = LocalGlassColors.current.onGlass
    let type = LocalAppTypography.current
    Column(Modifier.empty.fillMaxWidth(), spacing: 10) {
        BasicText("Setup Server", style: type.displaySmall.copy(color: color))
        BasicText("Dune: Part Two", style: type.headlineMedium.copy(color: color))
        BasicText("Continue watching · Season 2", style: type.titleMedium.copy(color: color))
        BasicText(
            """
            Paul Atreides unites with Chani and the Fremen while seeking revenge against the \
            conspirators who destroyed his family.
            """,
            style: type.bodyMedium.copy(color: color.copy(alpha: 0.85)),
        )
        BasicText(
            "4K · DOLBY VISION · ATMOS · 2024 · 2H 46M · PG-13",
            style: type.labelSmall.copy(color: color.copy(alpha: 0.75)),
        )
        DemoRow(spacing: 12) {
            HourGlassButton("Play", hazeState: hazeState, onClick: {})
            HourGlassButton("Resume 1:12:04", hazeState: hazeState, onClick: {})
            HourGlassButton("Trailer", hazeState: hazeState, onClick: {})
        }
    }
}
