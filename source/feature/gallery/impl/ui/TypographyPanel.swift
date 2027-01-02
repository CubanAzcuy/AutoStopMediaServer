import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A font the screen can pick: its name, the family, and how to write it in code.
struct FontChoice {
    let name: String
    let family: FontFamily
    let code: String
}

/// The fonts every device has, then the Google Fonts (downloaded on first use, or bundled).
let fontChoices: [FontChoice] =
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

private let panelShape = Shape.rounded(20)

/// The glass panel with the menu.
@Composable
func TypePanel(
    state: TypographyState,
    update: @escaping Update<TypographyState>,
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
        switch state.editing {
            case .menu:
                key("menu") { CategoryMenu(state: state, update: update, hazeState: hazeState) }
            case .all:
                key("all") {
                    CategoryEditor(
                        state: state,
                        update: update,
                        category: nil,
                        hazeState: hazeState,
                    )
                }
            case .category(let category):
                key(category) {
                    CategoryEditor(
                        state: state,
                        update: update,
                        category: category,
                        hazeState: hazeState,
                    )
                }
        }
    }
}

/// Level 1: All, then each category with its settings. OK opens it.
@Composable
private func CategoryMenu(
    state: TypographyState,
    update: @escaping Update<TypographyState>,
    hazeState: HazeState,
) {
    let focus = remember { FocusRequester() }
    let rows =
        [(label: "All", detail: "One font for everything")]
        + TypeCategory.allCases.map { category in
            let style = state.styles[category.rawValue]
            return (
                label: category.label,
                detail: style.summary(fontName: fontChoices[style.font].name),
            )
        }
    let focusRow = state.lastRow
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
                onClick: { update { $0.opening(row: index) } },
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
    state: TypographyState,
    update: @escaping Update<TypographyState>,
    category: TypeCategory?,
    hazeState: HazeState,
) {
    let firstRow = remember { FocusRequester() }
    let styles = state.styles
    let fonts = Set(styles.map(\.font))
    let selectedFont =
        category.map { styles[$0.rawValue].font } ?? (fonts.count == 1 ? styles[0].font : -1)
    PanelHeading(
        "‹  \(category?.label ?? "All")",
        onClick: { update { $0.closing() } },
    )
    LazyColumn(verticalArrangement: .spacedBy(4)) { list in
        if let category {
            adjusterRows(
                list,
                category: category,
                style: styles[category.rawValue],
                update: update,
                hazeState: hazeState,
                firstRow: firstRow,
            )
            lineRows(
                list,
                category: category,
                style: styles[category.rawValue],
                update: update,
                hazeState: hazeState,
            )
        }
        list.item(key: "font-heading", contentType: "heading") {
            PanelHeading("Font", small: true)
        }
        fontRows(
            list,
            category: category,
            selected: selectedFont,
            update: update,
            hazeState: hazeState,
            firstRow: firstRow,
        )
    }
    LaunchedEffect(runOnce) { _ in _ = await firstRow.requestWhenReady() }
}

/// What `category` can be adjusted by.
private func adjusterRows(
    _ list: LazyListScope,
    category: TypeCategory,
    style: TypeStyle,
    update: @escaping Update<TypographyState>,
    hazeState: HazeState,
    firstRow: FocusRequester,
) {
    list.item(key: "size", contentType: "adjuster") {
        AdjustRow(
            label: "Size",
            value: "\(signedNumber(style.sizeDelta, decimals: 0)) sp",
            hazeState: hazeState,
            modifier: Modifier.empty.focusRequester(firstRow),
            onFocused: { update { $0.with { next in next.preview = nil } } },
            onStep: { step in
                update { $0.stepping(category) { style in style.steppingSize(step) } }
            },
        )
    }
    list.item(key: "weight", contentType: "adjuster") {
        AdjustRow(
            label: "Weight",
            value: galleryWeightNames[style.weight],
            hazeState: hazeState,
            modifier: .empty,
            onFocused: { update { $0.with { next in next.preview = nil } } },
            onStep: { step in
                update { $0.stepping(category) { style in style.steppingWeight(step) } }
            },
        )
    }
}

private func lineRows(
    _ list: LazyListScope,
    category: TypeCategory,
    style: TypeStyle,
    update: @escaping Update<TypographyState>,
    hazeState: HazeState,
) {
    list.item(key: "spacing", contentType: "adjuster") {
        AdjustRow(
            label: "Spacing",
            value: "\(signedNumber(style.letterSpacing, decimals: 2)) em",
            hazeState: hazeState,
            modifier: .empty,
            onFocused: { update { $0.with { next in next.preview = nil } } },
            onStep: { step in
                update { $0.stepping(category) { style in style.steppingSpacing(step) } }
            },
        )
    }
    list.item(key: "line height", contentType: "adjuster") {
        AdjustRow(
            label: "Line height",
            value: "\(signedNumber(style.lineHeightDelta, decimals: 0)) sp",
            hazeState: hazeState,
            modifier: .empty,
            onFocused: { update { $0.with { next in next.preview = nil } } },
            onStep: { step in
                update { $0.stepping(category) { style in style.steppingLineHeight(step) } }
            },
        )
    }
}

private func fontRows(
    _ list: LazyListScope,
    category: TypeCategory?,
    selected: Int,
    update: @escaping Update<TypographyState>,
    hazeState: HazeState,
    firstRow: FocusRequester,
) {
    list.itemsIndexed(
        fontChoices,
        key: { _, choice in "font-\(choice.name)" },
        contentType: { _, _ in "font" },
    ) { index, choice in
        FontRow(
            choice: choice,
            selected: index == selected,
            hazeState: hazeState,
            modifier: category == nil && index == max(selected, 0)
                ? Modifier.empty.focusRequester(firstRow) : .empty,
            onFocused: { update { $0.with { next in next.preview = index } } },
            onClick: {
                if let category {
                    update { $0.stepping(category) { style in style.withFont(index) } }
                } else {
                    update { $0.pickingEverywhere(font: index) }
                }
            },
        )
    }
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
        ) { placed in
            BasicText(
                text,
                modifier: placed.then(resting)
                    .focusProperties { $0.canFocus = false }
                    .clickable { onClick() },
                style: style.copy(color: ink),
            )
        }
    } else {
        BasicText(text, modifier: resting, style: style.copy(color: ink))
    }
}
