import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

// The controls with a native counterpart. On an iPhone, an iPad and a Mac they are the library's
// Cupertino ones, looking as the system's; an Apple TV keeps the app's own, which each function
// here gets as `own`. `android/PlatformControls.swift` and `linux/PlatformControls.swift` have the
// same signatures.

#if os(iOS)

/// The widest a segmented control gets.
let segmentsWidth: CGFloat = 320
/// Around a sheet's content.
let sheetPadding: CGFloat = 24
/// A Mac's sheet is a card as wide as this, and takes at most this share of the window's height.
let macSheetWidth: CGFloat = 460
let macSheetHeightShare: CGFloat = 0.8
/// The room a segmented control takes in the tray's place, that of the app's own tray, which the
/// search field fills.
let trayHeight: CGFloat = 52
/// A text field on a glass card: a translucent white ground, as the glass insets use, its corners
/// and the room inside it.
private let fieldGround = Color(1, 1, 1, 0.12)
private let fieldShape = Shape.rounded(10)
private let fieldHeight: CGFloat = 44
private let fieldSide: CGFloat = 12
private let fieldAir: CGFloat = 11

/// A sheet: the library's, holding the app's content, as high as that content.
@Composable
func PlatformSheet(
    onDismiss: @escaping () -> Void,
    spacing: CGFloat,
    content: @escaping () -> Void,
    own: () -> Void,
) {
    #if targetEnvironment(macCatalyst)
    MacSheetCard(onDismiss: onDismiss, spacing: spacing, content: content)
    #else
    let shown = remember { mutableStateOf(true) }
    let height = remember { mutableStateOf(CGFloat(0)) }
    let detent: SheetDetent = height.value > 0 ? .height(height.value) : .medium
    Sheet(isPresented: shown, detents: [detent], showsGrabber: true, onDismiss: onDismiss) {
        let scroll = rememberScrollState()
        Box(Modifier.empty.fillMaxSize().verticalScroll(scroll)) {
            Column(
                Modifier.empty.fillMaxWidth()
                    .onSizeChanged { height.value = $0.height }
                    .imePadding()
                    .padding(sheetPadding),
                spacing: spacing,
            ) {
                content()
            }
        }
    }
    #endif
}

/// A question or a notice: the library's alert. `cancel` alone is a notice's OK.
@Composable
func PlatformAlert(
    title: String,
    message: String,
    cancel: PlatformChoice,
    confirm: PlatformChoice?,
    own: () -> Void,
) {
    let shown = remember { mutableStateOf(true) }
    var actions = [AlertAction.cancel(cancel.label, action: cancel.action)]
    if let confirm {
        actions.append(
            AlertAction(
                confirm.label,
                role: confirm.destructive ? .destructive : nil,
                action: confirm.action,
            )
        )
    }
    Alert(title, isPresented: shown, message: message, actions: actions)
}

/// A few things to do, listed in a sheet: on a Mac push buttons; elsewhere the library's rows in
/// one group, those that undo or end something in red.
@Composable
public func PlatformSheetRows(_ choices: [PlatformChoice], own: () -> Void) {
    #if targetEnvironment(macCatalyst)
    MacSheetButtons(choices)
    #else
    Section {
        for choice in choices {
            key(choice.label) {
                ListRow(
                    title: choice.label,
                    subtitle: choice.detail,
                    titleColor: choice.destructive ? LocalColorScheme.current.red : nil,
                    onClick: choice.action,
                )
            }
        }
    }
    #endif
}

/// A labelled text field: the library's `TextField`, or its `SecureField` for a password.
@Composable
func PlatformTextField(
    value: String,
    onValueChange: @escaping (String) -> Void,
    label: String?,
    placeholder: String?,
    supportingText: String?,
    errorText: String?,
    enabled: Bool,
    secure: Bool,
    keyboardOptions: KeyboardOptions,
    modifier: Modifier = .empty,
    onImeAction: (() -> Void)?,
    own: (Modifier) -> Void,
) {
    let text = Binding(get: { value }, set: onValueChange)
    let typography = LocalTypography.current
    let colors = LocalColorScheme.current
    let actions = KeyboardActions(
        onDone: { onImeAction?() },
        onGo: { onImeAction?() },
        onNext: { onImeAction?() },
        onSearch: { onImeAction?() },
        onSend: { onImeAction?() },
    )
    Column(modifier, spacing: 6) {
        if let label {
            Text(
                label,
                style: typography.footnote,
                color: errorText == nil ? colors.secondaryLabel : colors.red,
            )
        }
        FieldInGlassInk(
            placeholder ?? label ?? "",
            text: text,
            secure: secure,
            enabled: enabled,
            keyboardOptions: keyboardOptions,
            keyboardActions: actions,
        )
        if let below = errorText ?? supportingText {
            Text(
                below,
                style: typography.footnote,
                color: errorText == nil ? colors.secondaryLabel : colors.red,
            )
        }
    }
}

/// The library's field. On a Mac as the system draws it; elsewhere plain, on the app's own ground:
/// its bordered style is solid black in the dark, which is a hole in a glass card. There its text
/// and placeholder take the glass's ink.
@Composable
private func FieldInGlassInk(
    _ placeholder: String,
    text: Binding<String>,
    secure: Bool,
    enabled: Bool,
    keyboardOptions: KeyboardOptions,
    keyboardActions: KeyboardActions,
) {
    #if targetEnvironment(macCatalyst)
    if secure {
        SecureField(
            placeholder,
            text: text,
            modifier: Modifier.empty.fillMaxWidth(),
            enabled: enabled,
            keyboardActions: keyboardActions,
        )
    } else {
        TextField(
            placeholder,
            text: text,
            modifier: Modifier.empty.fillMaxWidth(),
            enabled: enabled,
            keyboardOptions: keyboardOptions,
            keyboardActions: keyboardActions,
        )
    }
    #else
    PlainFieldInGlassInk(
        placeholder,
        text: text,
        secure: secure,
        enabled: enabled,
        keyboardOptions: keyboardOptions,
        keyboardActions: keyboardActions,
    )
    #endif
}

#if !targetEnvironment(macCatalyst)
@Composable
private func PlainFieldInGlassInk(
    _ placeholder: String,
    text: Binding<String>,
    secure: Bool,
    enabled: Bool,
    keyboardOptions: KeyboardOptions,
    keyboardActions: KeyboardActions,
) {
    let ink = LocalGlassColors.current.onGlass
    var colors = LocalColorScheme.current
    colors.label = ink
    colors.tertiaryLabel = ink.copy(alpha: 0.5)
    let ground = Modifier.empty.heightIn(min: fieldHeight)
        .background(fieldGround, shape: fieldShape)
        .padding(horizontal: fieldSide, vertical: fieldAir)
    ComposeTheme(colorScheme: colors) {
        if secure {
            SecureField(
                placeholder,
                text: text,
                style: .plain,
                modifier: ground,
                enabled: enabled,
                keyboardActions: keyboardActions,
            )
        } else {
            TextField(
                placeholder,
                text: text,
                style: .plain,
                modifier: ground,
                enabled: enabled,
                keyboardOptions: keyboardOptions,
                keyboardActions: keyboardActions,
            )
        }
    }
}
#endif
#endif

/// Here opening search focuses the field; typing starts when it is picked.
let openingSearchStartsTyping = false
