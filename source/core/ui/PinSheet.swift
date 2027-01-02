import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// A PIN is this many digits.
public let pinLength = 4

/// The pad's keys, row by row: digits, then delete, 0, and nothing.
private let padRows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [deleteKey, "0", ""]]
private let deleteKey = "⌫"
/// A key is 56 square; a phone widens it.
private let keyHeightAll: CGFloat = 56
private let keyCorner: CGFloat = 14

/// The number keys of a keyboard or a remote, the top row and the number pad.
private let digitKeys: [Key: Character] = [
    .Zero: "0", .One: "1", .Two: "2", .Three: "3", .Four: "4", .Five: "5", .Six: "6", .Seven: "7",
    .Eight: "8", .Nine: "9",
    .NumPad0: "0", .NumPad1: "1", .NumPad2: "2", .NumPad3: "3", .NumPad4: "4", .NumPad5: "5",
    .NumPad6: "6", .NumPad7: "7", .NumPad8: "8",
    .NumPad9: "9",
]

/// Asks for a 4-digit PIN in a `HourGlassSheet`: `title` ("Enter Alex's PIN"), `message` under it
/// (help, or why the last try was wrong), four dots, and a number pad (taps, clicks, D-pad and OK;
/// number keys and delete work too). Once 4 digits are in it calls `onEntered` and clears, ready
/// for another try. Back calls `onDismiss`.
@Composable
public func PinSheet(
    _ title: String,
    message: String?,
    onEntered: @escaping (String) -> Void,
    onDismiss: @escaping () -> Void,
) {
    HourGlassSheet(onDismiss: onDismiss, size: .medium) {
        PinPad(title, message: message, onEntered: onEntered)
    }
}

@Composable
private func PinPad(_ title: String, message: String?, onEntered: @escaping (String) -> Void) {
    let digits = remember { mutableStateOf("") }
    let firstKey = remember { FocusRequester() }
    let pad = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    let ink = LocalGlassColors.current.onGlass
    let compact = LocalWindowClass.current == .compact
    let keyWidth: CGFloat = compact ? 88 : keyHeightAll
    let keyHeight = keyHeightAll

    // A remote and a keyboard start on the first key. A finger or a mouse gives no key the focus
    // (the request is refused), so the pad itself takes it: typed digits need something focused to
    // arrive.
    LaunchedEffect(runOnce) { _ in
        if await !firstKey.requestWhenReady() { _ = await pad.requestWhenReady() }
    }
    let byKeys = remote || LocalInputModeManager.current.inputMode == .keyboard
    // The keys are heard above the focus target, as they must be.
    let target = Modifier.empty.focusRequester(pad).focusProperties { $0.canFocus = !byKeys }
        .focusable()

    Column(
        Modifier.empty.fillMaxWidth()
            .onPreviewKeyEvent { heard($0, into: digits, onEntered: onEntered) }
            .then(target),
        horizontalAlignment: .center,
    ) {
        PinHeading(title, message: message)
        Spacer(Modifier.empty.height(20))
        PinDots(filled: digits.value.count, ink: ink)
        Spacer(Modifier.empty.height(24))
        PinKeys(
            width: keyWidth,
            height: keyHeight,
            firstKey: firstKey,
            onKey: { press($0, into: digits, onEntered: onEntered) },
        )
    }
}

/// The number pad, row by row.
@Composable
private func PinKeys(
    width keyWidth: CGFloat,
    height keyHeight: CGFloat,
    firstKey: FocusRequester,
    onKey: @escaping (String) -> Void,
) {
    Column(spacing: 10) {
        for (rowIndex, row) in padRows.enumerated() {
            key(rowIndex) {
                Row(spacing: 10) {
                    for label in row {
                        key(label) {
                            if label.isEmpty {
                                Spacer(Modifier.empty.size(keyWidth, keyHeight))
                            } else {
                                PinKey(
                                    label,
                                    width: keyWidth,
                                    height: keyHeight,
                                    modifier: label == "1"
                                        ? Modifier.empty.focusRequester(firstKey) : .empty,
                                ) {
                                    onKey(label)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private func PinHeading(_ title: String, message: String?) {
    let ink = LocalGlassColors.current.onGlass
    let typography = LocalAppTypography.current
    BasicText(title, style: typography.headlineSmall.copy(color: ink, textAlign: .center))
    if let message {
        BasicText(
            message,
            style: typography.bodyMedium.copy(color: ink.copy(alpha: 0.85), textAlign: .center),
        )
    }
}

/// A key of the pad pressed: delete, or a digit.
private func press(
    _ label: String,
    into digits: MutableState<String>,
    onEntered: (String) -> Void,
) {
    if label == deleteKey {
        digits.value = String(digits.value.dropLast())
    } else {
        typeDigit(Character(label), into: digits, onEntered: onEntered)
    }
}

/// A key of a keyboard or a remote: true when it was the pad's.
private func heard(
    _ event: KeyEvent,
    into digits: MutableState<String>,
    onEntered: (String) -> Void,
) -> Bool {
    if event.type != .KeyDown { return false }
    if let digit = digitKeys[event.key] {
        typeDigit(digit, into: digits, onEntered: onEntered)
        return true
    }
    if event.key == .Backspace || event.key == .Delete {
        press(deleteKey, into: digits, onEntered: onEntered)
        return true
    }
    return false
}

/// `filled` of `pinLength` dots filled.
@Composable
private func PinDots(filled: Int, ink: Color) {
    Row(spacing: 16) {
        for index in 0..<pinLength {
            key(index) {
                Box(
                    Modifier.empty.size(16).border(2, ink, shape: .circle)
                        .background(index < filled ? ink : Color(0x0000_0000), shape: .circle)
                )
            }
        }
    }
}

/// One key: the platform's own button (`PlatformGlassButton`), else the app's, white with black ink
/// when focused, faint otherwise.
@Composable  // composelint:ignore ModifierNotUsedAtRoot, ModifierReused - one is drawn
private func PinKey(
    _ label: String,
    width: CGFloat,
    height: CGFloat,
    modifier: Modifier = .empty,
    onClick: @escaping () -> Void,
) {
    let style = LocalAppTypography.current.titleLarge
    PlatformGlassButton(
        label,
        onClick: onClick,
        enabled: true,
        prominent: false,
        iconSpacing: 0,
        modifier: modifier.width(width),
        icon: nil,
    ) {
        HourGlassRow(
            onClick: onClick,
            modifier: modifier.size(width, height),
            contentAlignment: .center,
            cornerRadius: keyCorner,
            restingAlpha: 0.1,
            liftedScale: 1.08,
            horizontalPadding: 0,
            verticalPadding: 0,
        ) { ink in
            BasicText(label, style: style.copy(color: ink))
        }
    }
}

/// Adds `digit`. The last one gives the whole PIN to `onEntered` and starts over.
private func typeDigit(
    _ digit: Character,
    into digits: MutableState<String>,
    onEntered: (String) -> Void,
) {
    let now = digits.value + String(digit)
    if now.count < pinLength {
        digits.value = now
        return
    }
    digits.value = ""
    onEntered(now)
}
