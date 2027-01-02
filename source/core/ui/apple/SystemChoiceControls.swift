import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

#if os(iOS)
// The search field, the segmented control and the button that are the system's.

/// The search field: the library's, in the phone style. In the TV style `own` stays, the field that
/// fills the tray.
@Composable
func PlatformSearchField(
    query: String,
    onQueryChange: @escaping (String) -> Void,
    onSubmit: @escaping (String) -> Void,
    modifier: Modifier = .empty,
    own: (Modifier) -> Void,
) {
    if LocalLayoutStyle.current == .phone {
        SearchField(
            text: Binding(get: { query }, set: onQueryChange),
            modifier: modifier,
            onSubmit: { onSubmit(query) },
        )
    } else {
        own(modifier)
    }
}

/// One of a few, all shown: the system's segmented control. `requestInitialFocus`: a keyboard
/// starts at the selected segment. `inTray`: it stands where the app's tray would, and takes that
/// much height.
@Composable
public func PlatformSegmented(
    _ labels: [String],
    selected: Int,
    onSelect: @escaping (Int) -> Void,
    modifier: Modifier = .empty,
    requestInitialFocus: Bool = false,
    inTray: Bool = false,
    own: (Modifier) -> Void,
) {
    let focus = remember { FocusRequester() }
    // The control is only as wide as its labels need. In the tray's place it may be wider than a
    // form's, and the search field, which fills that place, is never narrower.
    let place =
        inTray
        ? Modifier.empty.height(trayHeight).widthIn(min: segmentsWidth)
        : Modifier.empty.widthIn(max: segmentsWidth).fillMaxWidth()
    Box(modifier.then(place), contentAlignment: .center) {
        SegmentedControl(
            selection: Binding(get: { selected }, set: onSelect),
            segments: labels,
            focusRequester: focus,
        )
    }
    LaunchedEffect(requestInitialFocus) { _ in
        if requestInitialFocus { _ = await focus.requestWhenReady() }
    }
}

/// A form's button: the system's, tinted where it's the main one. `busy` shows its spinner.
@Composable
public func PlatformButton(
    _ label: String,
    onClick: @escaping () -> Void,
    modifier: Modifier = .empty,
    enabled: Bool = true,
    busy: Bool = false,
    prominent: Bool = true,
    own: () -> Void,
) {
    Button(
        label,
        modifier: modifier,
        style: platformButtonStyle(prominent: prominent),
        controlSize: .large,
        enabled: enabled,
        isLoading: busy,
        onClick: onClick,
    )
}
#endif
