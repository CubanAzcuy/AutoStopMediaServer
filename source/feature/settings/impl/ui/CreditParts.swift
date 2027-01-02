import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let lineShape = Shape.rounded(14)

/// Name, detail and address, one under the other. Call it inside a column.
@Composable
func CreditHeading(_ credit: Credit) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    BasicText(credit.name, style: typography.titleLarge.copy(color: ink))
    if !credit.detail.isEmpty {
        BasicText(credit.detail, style: typography.bodySmall.copy(color: ink.copy(alpha: 0.75)))
    }
    if let url = credit.url {
        BasicText(url, style: typography.bodySmall.copy(color: ink.copy(alpha: 0.75)))
    }
}

@Composable
func NoticeParagraph(_ text: String) {
    BasicText(
        text,
        style: LocalAppTypography.current.bodyMedium.copy(color: LocalGlassColors.current.onGlass),
    )
}

@Composable
func CreditRow(
    _ credit: Credit,
    hazeState: HazeState,
    selected: Bool,
    modifier: Modifier = .empty,
    onFocused: @escaping () -> Void,
    onClick: @escaping () -> Void,
) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    Column(
        modifier
            .fillMaxWidth()
            .clip(lineShape)
            .onFocusChanged { if $0.isFocused { onFocused() } }
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                role: .button,
                onClick: onClick,
            )
            .glassPill(hazeState, selected: selected, focused: lit, shape: lineShape)
            .padding(horizontal: 18, vertical: 10)
    ) {
        BasicText(
            credit.name,
            style: typography.titleSmall.copy(color: ink),
            overflow: .ellipsis,
            maxLines: 1,
        )
        if !credit.detail.isEmpty {
            BasicText(
                credit.detail,
                style: typography.bodySmall.copy(color: ink.copy(alpha: 0.7)),
                overflow: .ellipsis,
                maxLines: 1,
            )
        }
    }
}
