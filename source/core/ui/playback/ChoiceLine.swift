import SwiftMultiplatform
import SwiftMultiplatformRuntime

private let lineShape = Shape.rounded(12)
private let nameWidth: CGFloat = 110
private let lockSize: CGFloat = 14

/// One line: an optional `name` column ("AUDIO"), the `value` and its `detail` under it, and a
/// check when `picked` or a › when `onClick` opens more. Not focusable without `onClick`. Focused,
/// it turns solid white with black text, so the selection is plain. Fonts by the typography table:
/// the value in the buttons font, the rest in the metadata font.
@Composable
public func ChoiceLine(
    name: String?,
    value: String,
    detail: String?,
    onClick: (() -> Void)?,
    modifier: Modifier = .empty,
    picked: Bool = false,
    detailLines: Int = 1,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source) && onClick != nil
    let ink = lit ? Color(0xFF00_0000) : LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    Row(
        modifier
            .fillMaxWidth()
            .clip(lineShape)
            .background(lit ? Color(0xFFFF_FFFF) : Color(0x0000_0000))
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                enabled: onClick != nil,
                role: .button,
                onClick: onClick ?? {},
            )
            .padding(horizontal: 14, vertical: 10),
        verticalAlignment: .center,
    ) {
        if let name {
            BasicText(
                name.uppercased(),
                modifier: Modifier.empty.width(nameWidth),
                style: typography.labelSmall.copy(color: ink.copy(alpha: 0.7)),
            )
        }
        Column(Modifier.empty.weight(1), spacing: 2) {
            BasicText(
                value,
                style: typography.labelLarge.copy(color: ink),
                overflow: .ellipsis,
                maxLines: 1,
            )
            if let detail, !detail.isEmpty {
                BasicText(
                    detail,
                    style: typography.bodySmall.copy(color: ink.copy(alpha: 0.75)),
                    overflow: .ellipsis,
                    maxLines: detailLines,
                )
            }
        }
        if picked {
            BasicText("✓", style: typography.labelLarge.copy(color: ink))
        } else if name != nil && onClick != nil {
            BasicText(
                "›",
                style: typography.labelLarge.copy(color: ink.copy(alpha: lit ? 1 : 0.6)),
            )
        } else if name != nil {
            // Nothing else to pick: the only version or track there is.
            LockIcon(size: lockSize, color: ink.copy(alpha: 0.7), contentDescription: "Only one")
        }
    }
}
