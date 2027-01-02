import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

#if targetEnvironment(macCatalyst)
// A sheet as a Mac shows it: a card with its buttons.

/// A Mac's sheet: a card over the dimmed window, closed by Escape or its Done button (a click
/// beside it does nothing, as the system's).
@Composable
func MacSheetCard(
    onDismiss: @escaping () -> Void,
    spacing: CGFloat,
    content: @escaping () -> Void,
) {
    let shown = remember { mutableStateOf(true) }
    let maxHeight = LocalWindowInfo.current.containerSize.height * macSheetHeightShare
    Sheet(isPresented: shown, onDismiss: onDismiss) {
        let scroll = rememberScrollState()
        Box(
            Modifier.empty.widthIn(max: macSheetWidth).fillMaxWidth().heightIn(max: maxHeight)
                .verticalScroll(scroll)
        ) {
            Column(Modifier.empty.fillMaxWidth().padding(sheetPadding), spacing: spacing) {
                content()
                Box(Modifier.empty.fillMaxWidth().padding(top: 12), contentAlignment: .centerEnd) {
                    Button(
                        "Done",
                        style: .bordered,
                        controlSize: .large,
                        onClick: { shown.value = false },
                    )
                }
            }
        }
    }
}

/// A sheet's choices on a Mac: push buttons as wide as the sheet, what one does in small print
/// under it.
@Composable
func MacSheetButtons(_ choices: [PlatformChoice]) {
    Column(Modifier.empty.fillMaxWidth(), spacing: 8) {
        for choice in choices {
            key(choice.label) {
                MacSheetButton(choice)
            }
        }
    }
}

@Composable
private func MacSheetButton(_ choice: PlatformChoice) {
    Column(Modifier.empty.fillMaxWidth(), spacing: 2, horizontalAlignment: .center) {
        Button(
            choice.label,
            modifier: Modifier.empty.fillMaxWidth(),
            style: .bordered,
            controlSize: .large,
            onClick: choice.action,
        )
        if let detail = choice.detail {
            Text(
                detail,
                style: LocalTypography.current.footnote,
                color: LocalColorScheme.current.secondaryLabel,
            )
        }
    }
}
#endif
