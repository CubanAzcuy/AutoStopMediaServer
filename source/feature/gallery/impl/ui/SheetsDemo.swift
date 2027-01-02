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
            OpenSheet(
                sheet.value,
                address: address.value,
                onAddressChange: { address.value = $0 },
                onClose: { sheet.value = nil },
            )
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
private func OpenSheet(
    _ sheet: SheetKind?,
    address: String,
    onAddressChange: @escaping (String) -> Void,
    onClose: @escaping () -> Void,
) {
    switch sheet {
        case .confirm:
            ConfirmSheet(
                title: "Leave?",
                message: "Watching time keeps counting while you are away.",
                confirmLabel: "Leave",
                cancelLabel: "Keep watching",
                onConfirm: onClose,
                onDismiss: onClose,
            )
        case .notice:
            NoticeSheet(
                title: "Can't play this now",
                message: "It is past bedtime.",
                onOk: onClose,
            )
        case .pin:
            PinSheet(
                "Enter Alex's PIN",
                message: "Any four digits.",
                onEntered: { _ in onClose() },
                onDismiss: onClose,
            )
        case .address:
            DemoAddressSheet(address, onAddressChange: onAddressChange, onClose: onClose)
        case .linkCode:
            DemoLinkCodeSheet(onClose: onClose)
        case nil:
            break
    }
}

@Composable
private func DemoAddressSheet(
    _ address: String,
    onAddressChange: @escaping (String) -> Void,
    onClose: @escaping () -> Void,
) {
    AddressSheet(
        title: "Where is the server?",
        message: "A made-up sheet: type an address.",
        address: address,
        label: "Address",
        submitLabel: "Look it up",
        notice: address.isEmpty ? nil : "Looking it up…",
        onAddressChange: onAddressChange,
        onSubmit: {},
        onDismiss: onClose,
    )
}

@Composable
private func DemoLinkCodeSheet(onClose: @escaping () -> Void) {
    LinkCodeSheet(
        title: "Link a service",
        message: "Scan the code, or type it at media.example/link.",
        code: "K7QX2M",
        url: "https://media.example/link",
        actionLabel: "Cancel",
        onAction: onClose,
        onClose: onClose,
    )
}
