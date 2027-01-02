import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let rowShape = Shape.rounded(12)

/// A level 1 row: label, and the category's settings under it.
@Composable
func MenuRow(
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
func AdjustRow(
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
    ) { placed in
        BasicText(
            arrow,
            modifier:
                placed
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
func FontRow(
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
