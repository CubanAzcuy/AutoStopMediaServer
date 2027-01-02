import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Which of the sheets is open.
private enum SheetKind: CaseIterable, Equatable {
    case confirm, notice, pin, address, linkCode

    var title: String {
        switch self {
            case .confirm: "Confirm sheet"
            case .notice: "Notice sheet"
            case .pin: "PIN sheet"
            case .address: "Address sheet"
            case .linkCode: "Link code sheet"
        }
    }
}

@Composable
func SheetsDemo(onBack: @escaping () -> Void) {
    let sheet = remember { mutableStateOf(SheetKind?.none) }
    let address = remember { mutableStateOf("") }
    DemoScreen(
        .sheets,
        onBack: onBack,
        spacing: 12,
        overlay: { _ in
            OpenSheet(sheet: sheet, address: address)
        },
    ) { _ in
        let style = LocalAppTypography.current.labelLarge
        for kind in SheetKind.allCases {
            key(kind) {
                HourGlassRow(
                    onClick: { sheet.value = kind },
                    modifier: Modifier.empty.widthIn(max: 420).fillMaxWidth(),
                ) { ink in
                    BasicText(kind.title, style: style.copy(color: ink))
                }
            }
        }
    }
}

@Composable
private func OpenSheet(sheet: MutableState<SheetKind?>, address: MutableState<String>) {
    switch sheet.value {
        case .confirm:
            ConfirmSheet(
                title: "Leave?",
                message: "Watching time keeps counting while you are away.",
                confirmLabel: "Leave",
                cancelLabel: "Keep watching",
                onConfirm: { sheet.value = nil },
                onDismiss: { sheet.value = nil },
            )
        case .notice:
            NoticeSheet(
                title: "Can't play this now",
                message: "It is past bedtime.",
                onOk: { sheet.value = nil },
            )
        case .pin:
            PinSheet(
                "Enter Alex's PIN",
                message: "Any four digits.",
                onEntered: { _ in sheet.value = nil },
                onDismiss: { sheet.value = nil },
            )
        case .address:
            AddressSheet(
                title: "Where is the server?",
                message: "A made-up sheet: type an address.",
                address: address.value,
                label: "Address",
                submitLabel: "Look it up",
                notice: address.value.isEmpty ? nil : "Looking it up…",
                onAddressChange: { address.value = $0 },
                onSubmit: {},
                onDismiss: { sheet.value = nil },
            )
        case .linkCode:
            LinkCodeSheet(
                title: "Link a service",
                message: "Scan the code, or type it at media.example/link.",
                code: "K7QX2M",
                url: "https://media.example/link",
                actionLabel: "Cancel",
                onAction: { sheet.value = nil },
                onClose: { sheet.value = nil },
            )
        case nil:
            break
    }
}
