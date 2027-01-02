import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// The header of a screen with Back: `BarGlass` and, on it, `CornerBackButton`; then `over`, for
/// what else stands on the glass. Nothing where Back isn't shown. Put it over the content: composed
/// before it with `zIndex(1)`, it is first in the focus order too. `glassHeight`: for a header
/// taller than the bar.
@Composable
public func BackBar(
    hazeState: HazeState,
    onBack: @escaping () -> Void,
    modifier: Modifier = .empty,
    glassHeight: CGFloat? = nil,
    inPhoneStyle: Bool = false,
    over: @escaping () -> Void = {},
) {
    let scroll = LocalTopBarScroll.current
    if backButtonShown(inPhoneStyle: inPhoneStyle) {
        Box(modifier.fillMaxWidth()) {
            BarGlass(hazeState: hazeState, height: glassHeight)
            CornerBackButton(hazeState: hazeState, onClick: onBack, inPhoneStyle: inPhoneStyle)
            BarFrame(modifier: .empty) {
                TopBarName(scroll, modifier: Modifier.empty.align(.center))
            }
            over()
        }
    }
}

/// The glass behind a top bar, from the window's top to the bar's foot: clear while the page is at
/// its top, coming as content goes under it. The content says how far it has scrolled
/// (`TopBarFollows…`, under `ProvideTopBarScroll`) and is a source of `hazeState`. It takes no
/// touches, so a Mac window is still dragged by it.
@Composable
public func BarGlass(
    hazeState: HazeState,
    modifier: Modifier = .empty,
    height: CGFloat? = nil,
) {
    let colors = LocalGlassColors.current
    let scroll = LocalTopBarScroll.current
    // Read only while drawing.
    let amount: () -> Float = { scroll?.amount ?? 0 }
    let statusBar = WindowInsets.statusBars.asPaddingValues().top
    let below =
        statusBar + windowButtonsInset().top + TopAppBarDefaults.topPadding
        + TopAppBarDefaults.height
    let line = windowButtonsLine()
    Box(
        modifier
            .fillMaxWidth()
            .height(height ?? line ?? below)
            .topBarFoot(scroll)
            .fadingGlass(
                hazeState,
                tint: colors.tint(colors.isDark ? 0.14 : 0.46),
                blurRadius: 24,
                amount: amount,
            ),
        contentAlignment: .bottomStart,
    ) {
        // A faint edge.
        Box(
            Modifier.empty.fillMaxWidth().height(0.5)
                .drawBehind { scope in scope.drawRect(Color(1, 1, 1, 0.14 * amount())) }
        ) {}
    }
}

/// What the lists in `content` report their scrolling to, for the bar's glass over them.
@Composable
public func ProvideTopBarScroll(content: @escaping () -> Void) {
    let scroll = remember { TopBarScroll() }
    CompositionLocalProvider(LocalTopBarScroll.provides(scroll)) { content() }
}

/// A screen with a `BackBar` over it: `content` is what the bar's glass blurs, its lists saying how
/// far they are scrolled (`TopBarFollows…`). `onBack` nil: there is nowhere to go back to, and no
/// bar. `backFirst`: Back is before the content in the focus order.
@Composable
public func BackPage(
    hazeState: HazeState,
    onBack: (() -> Void)?,
    modifier: Modifier = .empty,
    backFirst: Bool = true,
    inPhoneStyle: Bool = false,
    content: @escaping () -> Void,
) {
    ProvideTopBarScroll {
        Box(modifier.fillMaxSize()) {
            if backFirst, let onBack {
                BackBar(
                    hazeState: hazeState,
                    onBack: onBack,
                    modifier: Modifier.empty.zIndex(1),
                    inPhoneStyle: inPhoneStyle,
                )
            }
            Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) { content() }
            if !backFirst, let onBack {
                BackBar(hazeState: hazeState, onBack: onBack, inPhoneStyle: inPhoneStyle)
            }
        }
    }
}
