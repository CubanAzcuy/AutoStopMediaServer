import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Why the title didn't load, and another try.
@Composable
func TitleFailure(_ reason: String, hazeState: HazeState, onRetry: @escaping () -> Void) {
    let retry = remember { FocusRequester() }
    let remote = LocalInputStyle.current == .remote
    Column(
        Modifier.empty.fillMaxSize(),
        verticalArrangement: .spacedBy(16, alignment: VAlign.center),
        horizontalAlignment: .center,
    ) {
        ScreenError(reason, modifier: Modifier.empty.height(160))
        HourGlassButton(
            "Retry",
            hazeState: hazeState,
            onClick: onRetry,
            modifier: Modifier.empty.focusRequester(retry),
        )
    }
    LaunchedEffect(remote) { _ in
        if remote { _ = await retry.requestWhenReady() }
    }
}

/// The background follows the title that is open.
@Composable
func FollowsTitle(_ itemId: String?, info: MovieItemInfo?) {
    let backdrop = LocalBackdrop.current
    LaunchedEffect(itemId ?? "", info?.posterUrl ?? "") { _ in
        if let itemId, let url = info?.posterUrl { backdrop?.focus(id: itemId, imageUrl: url) }
    }
}
