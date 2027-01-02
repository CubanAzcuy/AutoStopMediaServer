import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let fieldShape = Shape.rounded(14)

/// The find field that floats over a list, on glass: a magnifier, the words, and a button that
/// clears them. A tap opens the keyboard; its search key calls `onSubmit` and puts it away.
/// `requester`: to move to it from the keyboard (Ctrl or Cmd with F).
@Composable
public func FindField(
    value: String,
    onValueChange: @escaping (String) -> Void,
    placeholder: String,
    hazeState: HazeState,
    modifier: Modifier = .empty,
    onSubmit: @escaping () -> Void = {},
    requester: FocusRequester? = nil,
) {
    let colors = LocalGlassColors.current
    let spare = remember { FocusRequester() }
    let focusManager = LocalFocusManager.current
    Box(
        modifier.clip(fieldShape)
            .hourGlass(
                hazeState,
                shape: fieldShape,
                tint: colors.tint(colors.isDark ? 0.16 : 0.46),
                blurRadius: 24,
                solidBlur: true,
            )
    ) {
        HourGlassTextField(
            value: value,
            onValueChange: onValueChange,
            modifier: Modifier.empty.fillMaxWidth().focusRequester(requester ?? spare),
            placeholder: placeholder,
            leadingIcon: { SearchIcon() },
            trailingIcon: value.isEmpty ? nil : { ClearFind(onClick: { onValueChange("") }) },
            keyboardOptions: KeyboardOptions(imeAction: .search),
            onImeAction: {
                focusManager.clearFocus()
                onSubmit()
            },
            height: 44,
        )
    }
}

/// A cross that empties the field.
@Composable
private func ClearFind(onClick: @escaping () -> Void) {
    let ink = LocalGlassColors.current.onGlass
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    Box(
        Modifier.empty.size(30).clip(.circle)
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                role: .button,
                onClick: onClick,
            )
            .background(lit ? Color(1, 1, 1, 0.3) : Color(1, 1, 1, 0), shape: .circle)
            .semantics { $0.contentDescription = "Clear" },
        contentAlignment: .center,
    ) {
        Canvas(Modifier.empty.size(12)) { scope in
            scope.drawLine(
                ink,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: scope.size.width, y: scope.size.height),
                strokeWidth: 2,
                cap: .round,
            )
            scope.drawLine(
                ink,
                start: CGPoint(x: scope.size.width, y: 0),
                end: CGPoint(x: 0, y: scope.size.height),
                strokeWidth: 2,
                cap: .round,
            )
        }
    }
}
