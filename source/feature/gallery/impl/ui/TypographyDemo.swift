import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A font the screen can pick: its name, the family, and how to write it in code.
private struct FontChoice {
    let name: String
    let family: FontFamily
    let code: String
}

/// The fonts every device has, then the Google Fonts (downloaded on first use, or bundled).
private let fontChoices: [FontChoice] =
    [
        FontChoice(name: "Default", family: .Default, code: ".Default"),
        FontChoice(name: "Serif", family: .Serif, code: ".Serif"),
        FontChoice(name: "Mono", family: .Monospace, code: ".Monospace"),
        FontChoice(name: "Cursive", family: .Cursive, code: ".Cursive"),
    ]
    + GoogleFonts.all.map {
        FontChoice(
            name: $0.name,
            family: $0.family,
            code: "GoogleFonts.\($0.name.replacing(" ", with: ""))",
        )
    }

/// The weights in the order of `galleryWeightNames`. Nil keeps each style's own weight.
private let fontWeights: [FontWeight?] = [nil, .Light, .Normal, .Medium, .SemiBold, .Bold, .Black]

private let panelShape = Shape.rounded(20)
private let rowShape = Shape.rounded(12)

/// The level of the menu.
enum TypeEditing: Equatable {
    case menu, all
    case category(TypeCategory)
}

/// What the playground has been set to.
struct TypographyState: Equatable {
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
        TypographyBody(state: state, hazeState: hazeState, onBack: onBack)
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
            return
                "    \(category.argument): \(style.code(fontCode: fontChoices[style.font].code)),\n"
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

/// The glass panel with the menu.
@Composable
func TypePanel(
    state: MutableState<TypographyState>,
    hazeState: HazeState,
    modifier: Modifier = .empty,
) {
    let colors = LocalGlassColors.current
    Column(
        modifier
            .hourGlass(
                hazeState,
                shape: panelShape,
                tint: colors.tint(0.12),
                blurRadius: 12,
                borderAlpha: 0.2,
            )
            .padding(10)
    ) {
        switch state.value.editing {
            case .menu:
                key("menu") { CategoryMenu(state: state, hazeState: hazeState) }
            case .all:
                key("all") { CategoryEditor(state: state, category: nil, hazeState: hazeState) }
            case .category(let category):
                key(category) {
                    CategoryEditor(state: state, category: category, hazeState: hazeState)
                }
        }
    }
}

/// Level 1: All, then each category with its settings. OK opens it.
@Composable
private func CategoryMenu(state: MutableState<TypographyState>, hazeState: HazeState) {
    let focus = remember { FocusRequester() }
    let rows =
        [(label: "All", detail: "One font for everything")]
        + TypeCategory.allCases.map { category in
            let style = state.value.styles[category.rawValue]
            return (
                label: category.label,
                detail: style.summary(fontName: fontChoices[style.font].name),
            )
        }
    let focusRow = state.value.lastRow
    PanelHeading("Typography")
    LazyColumn(verticalArrangement: .spacedBy(4)) { list in
        list.itemsIndexed(rows, key: { _, row in row.label }, contentType: { _, _ in "category" }) {
            index,
            row in
            MenuRow(
                label: row.label,
                detail: row.detail,
                hazeState: hazeState,
                modifier: index == focusRow ? Modifier.empty.focusRequester(focus) : .empty,
                onClick: { state.value = state.value.opening(row: index) },
            )
        }
    }
    // Coming back from level 2 lands on the category that was open.
    LaunchedEffect(runOnce) { _ in _ = await focus.requestWhenReady() }
}

/// Level 2: one category's adjusters, then its fonts. `category` nil means "All": fonts only.
/// Focusing a font previews it; OK picks it. Focusing an adjuster ends the preview.
@Composable
private func CategoryEditor(
    state: MutableState<TypographyState>,
    category: TypeCategory?,
    hazeState: HazeState,
) {
    let firstRow = remember { FocusRequester() }
    let styles = state.value.styles
    let fonts = Set(styles.map(\.font))
    let selectedFont =
        category.map { styles[$0.rawValue].font } ?? (fonts.count == 1 ? styles[0].font : -1)
    PanelHeading(
        "‹  \(category?.label ?? "All")",
        onClick: { state.value = state.value.closing() },
    )
    LazyColumn(verticalArrangement: .spacedBy(4)) { list in
        if let category {
            let style = styles[category.rawValue]
            list.item(key: "size", contentType: "adjuster") {
                AdjustRow(
                    label: "Size",
                    value: "\(signedNumber(style.sizeDelta, decimals: 0)) sp",
                    hazeState: hazeState,
                    modifier: Modifier.empty.focusRequester(firstRow),
                    onFocused: { state.value.preview = nil },
                    onStep: {
                        state.value = state.value.changing(
                            category,
                            to: state.value.styles[category.rawValue].steppingSize($0),
                        )
                    },
                )
            }
            list.item(key: "weight", contentType: "adjuster") {
                AdjustRow(
                    label: "Weight",
                    value: galleryWeightNames[style.weight],
                    hazeState: hazeState,
                    modifier: .empty,
                    onFocused: { state.value.preview = nil },
                    onStep: {
                        state.value = state.value.changing(
                            category,
                            to: state.value.styles[category.rawValue].steppingWeight($0),
                        )
                    },
                )
            }
            list.item(key: "spacing", contentType: "adjuster") {
                AdjustRow(
                    label: "Spacing",
                    value: "\(signedNumber(style.letterSpacing, decimals: 2)) em",
                    hazeState: hazeState,
                    modifier: .empty,
                    onFocused: { state.value.preview = nil },
                    onStep: {
                        state.value = state.value.changing(
                            category,
                            to: state.value.styles[category.rawValue].steppingSpacing($0),
                        )
                    },
                )
            }
            list.item(key: "line height", contentType: "adjuster") {
                AdjustRow(
                    label: "Line height",
                    value: "\(signedNumber(style.lineHeightDelta, decimals: 0)) sp",
                    hazeState: hazeState,
                    modifier: .empty,
                    onFocused: { state.value.preview = nil },
                    onStep: {
                        state.value = state.value.changing(
                            category,
                            to: state.value.styles[category.rawValue].steppingLineHeight($0),
                        )
                    },
                )
            }
        }
        list.item(key: "font-heading", contentType: "heading") {
            PanelHeading("Font", small: true)
        }
        list.itemsIndexed(
            fontChoices,
            key: { _, choice in "font-\(choice.name)" },
            contentType: { _, _ in "font" },
        ) { index, choice in
            FontRow(
                choice: choice,
                selected: index == selectedFont,
                hazeState: hazeState,
                modifier: category == nil && index == max(selectedFont, 0)
                    ? Modifier.empty.focusRequester(firstRow) : .empty,
                onFocused: { state.value.preview = index },
                onClick: {
                    if let category {
                        state.value = state.value.changing(
                            category,
                            to: state.value.styles[category.rawValue].withFont(index),
                        )
                    } else {
                        state.value = state.value.pickingEverywhere(font: index)
                    }
                },
            )
        }
    }
    LaunchedEffect(runOnce) { _ in _ = await firstRow.requestWhenReady() }
}

/// The panel's heading; with `onClick` (touch and pointer) it goes back to the menu.
@Composable
private func PanelHeading(_ text: String, small: Bool = false, onClick: (() -> Void)? = nil) {
    let typography = LocalAppTypography.current
    let strength: Float = small ? 0.7 : 1
    let ink = LocalGlassColors.current.onGlass.copy(alpha: strength)
    let resting = Modifier.empty.padding(start: 10, top: small ? 10 : 4, bottom: 6)
    let style = small ? typography.labelSmall : typography.titleSmall
    if let onClick {
        PlatformChipButton(
            onClick: onClick,
            enabled: true,
            content: { chipInk in
                BasicText(text, style: style.copy(color: chipInk))
            },
        ) {
            BasicText(
                text,
                modifier: resting.focusProperties { $0.canFocus = false }.clickable { onClick() },
                style: style.copy(color: ink),
            )
        }
    } else {
        BasicText(text, modifier: resting, style: style.copy(color: ink))
    }
}

/// A level 1 row: label, and the category's settings under it.
@Composable
private func MenuRow(
    label: String,
    detail: String,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    Column(
        modifier
            .fillMaxWidth()
            .clip(rowShape)
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                role: .button,
                onClick: onClick,
            )
            .glassPill(hazeState, selected: false, focused: lit, shape: rowShape)
            .padding(horizontal: 12, vertical: 8)
    ) {
        BasicText(label, style: typography.titleSmall.copy(color: ink))
        BasicText(
            detail,
            style: typography.bodySmall.copy(color: ink.copy(alpha: 0.7)),
            overflow: .ellipsis,
            maxLines: 1,
        )
    }
}

/// A level 2 adjuster: label and value; while focused, LEFT/RIGHT step the value by -1/+1. A finger
/// or a mouse presses the arrows.
@Composable
private func AdjustRow(
    label: String,
    value: String,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    onFocused: @escaping () -> Void,
    onStep: @escaping (Int) -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let remote = LocalInputStyle.current == .remote
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    let strength: Float = lit ? 1 : 0.8
    Row(
        modifier
            .fillMaxWidth()
            .clip(rowShape)
            .onFocusChanged { if $0.isFocused { onFocused() } }
            .onPreviewKeyEvent { event in
                if event.type != .KeyDown { return false }
                if event.key != Key.DirectionLeft && event.key != Key.DirectionRight {
                    return false
                }
                onStep(event.key == Key.DirectionLeft ? -1 : 1)
                return true
            }
            .focusable(interactionSource: source)
            .glassPill(hazeState, selected: false, focused: lit, shape: rowShape)
            .padding(horizontal: 12, vertical: 8),
        verticalAlignment: .center,
    ) {
        BasicText(
            label,
            modifier: Modifier.empty.weight(1),
            style: typography.titleSmall.copy(color: ink),
        )
        if !remote { StepArrow("‹", onClick: { onStep(-1) }) }
        BasicText(
            remote && lit ? "‹  \(value)  ›" : value,
            style: typography.bodySmall.copy(color: ink.copy(alpha: strength)),
        )
        if !remote { StepArrow("›", onClick: { onStep(1) }) }
    }
}

@Composable
private func StepArrow(_ arrow: String, onClick: @escaping () -> Void) {
    let style = LocalAppTypography.current.titleLarge
    let ink = LocalGlassColors.current.onGlass
    PlatformChipButton(
        onClick: onClick,
        enabled: true,
        content: { chipInk in BasicText(arrow, style: style.copy(color: chipInk)) },
    ) {
        BasicText(
            arrow,
            modifier: Modifier.empty
                .clip(rowShape)
                .focusProperties { $0.canFocus = false }
                .clickable { onClick() }
                .padding(horizontal: 12, vertical: 4),
            style: style.copy(color: ink),
        )
    }
}

/// A font in the list, its name drawn in that font. Focus previews it; OK picks it.
@Composable
private func FontRow(
    choice: FontChoice,
    selected: Bool,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    onFocused: @escaping () -> Void,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    let spacing = GoogleFonts.letterSpacing(choice.family)
    BasicText(
        (selected ? "✓  " : "") + choice.name,
        modifier:
            modifier
            .fillMaxWidth()
            .clip(rowShape)
            .onFocusChanged { if $0.isFocused { onFocused() } }
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                role: .button,
                onClick: onClick,
            )
            .glassPill(hazeState, selected: selected, focused: lit, shape: rowShape)
            .padding(horizontal: 12, vertical: 7),
        style: TextStyle(
            color: LocalGlassColors.current.onGlass,
            fontSize: .sp(15),
            fontFamily: choice.family,
            letterSpacing: .em(spacing),
        ),
        overflow: .ellipsis,
        maxLines: 1,
    )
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
