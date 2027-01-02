import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Two tabs, Art and Open source. In the TV style each is a list on the left and the focused
/// entry's license or attribution text on the right; in the phone style the list alone, and a tap
/// opens the text in a sheet. `AttributionsPage` and `CreditPane` are the ones for the form now
/// (the general ones beside this file, the phone's in the folder `phone`; the build writes the
/// choosers).
///
/// D-pad: Up/Down moves through the list and the right pane follows. OK (or Right) moves into the
/// text, where Up/Down scroll it. Left goes back to the list.
@Composable
public func AttributionsScreen(
    art: [Credit],
    openSource: [Credit],
    onBack: @escaping () -> Void,
    modifier: Modifier = .empty,
) {
    let tab = rememberSaveable { mutableStateOf(0) }
    let credits = tab.value == 0 ? art : openSource
    let tabs = [
        Toggle(label: "Art (\(art.count))", key: 0, selected: tab.value == 0),
        Toggle(label: "Open source (\(openSource.count))", key: 1, selected: tab.value == 1),
    ]
    GeometricBackground(modifier: modifier.then(underPlatformTopBar())) { hazeState in
        AttributionsPage(
            tabs,
            credits: credits,
            hazeState: hazeState,
            onTab: { tab.value = $0 },
            onBack: onBack,
        )
    }
}
