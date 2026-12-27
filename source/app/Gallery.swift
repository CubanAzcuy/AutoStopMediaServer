import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Every reusable part on one page, to look at them on each kind of device. It moves to a feature of its own later.
@Composable
func Gallery() {
    let backdrop = remember { Backdrop() }
    CompositionLocalProvider(LocalBackdrop.provides(backdrop)) {
        BackdropBackground { hazeState in
            GalleryPage(hazeState: hazeState)
        }
    }
}

/// What the gallery's controls have been set to.
private struct GalleryState: Equatable {
    var name = ""
    var password = ""
    var tab = 0
    var sheetOpen = false
    var clicks = 0
}

private let galleryTabs = ["Jellyfin", "Plex", "Quick Connect"]
private let galleryUsers = ["Alex", "Blair", "Casey", "Devon"]

@Composable
private func GalleryPage(hazeState: HazeState) {
    let state = remember { mutableStateOf(GalleryState()) }
    let first = remember { FocusRequester() }
    let scroll = rememberScrollState()
    let side = screenSidePadding()
    let gallery = state.value

    LaunchedEffect(true) { _ in
        _ = await first.requestWhenReady()
    }

    Column(Modifier.empty.fillMaxSize().safeDrawingPadding().verticalScroll(scroll), spacing: 20) {
        GalleryTop()
        Column(Modifier.empty.fillMaxWidth().padding(start: side, end: side, bottom: 32), spacing: 20) {
            ToggleGroup(galleryTabs.enumerated().map { Toggle(label: $0.element, key: $0.offset, selected: gallery.tab == $0.offset) },
                        hazeState: hazeState, onClick: { toggle in state.value.tab = toggle.key })
            GalleryButtons(hazeState: hazeState, clicks: gallery.clicks, firstRequester: first,
                           onClick: { state.value.clicks += 1 }, onOpenSheet: { state.value.sheetOpen = true })
            GalleryForm(hazeState: hazeState, name: gallery.name, password: gallery.password,
                        onName: { state.value.name = $0 }, onPassword: { state.value.password = $0 })
            GalleryAvatars()
            GalleryStatus(hazeState: hazeState)
            QrCode("https://plex.tv/link", size: 160)
        }
    }

    if gallery.sheetOpen {
        GallerySheet(hazeState: hazeState, onDismiss: { state.value.sheetOpen = false })
    }
}

@Composable
private func GalleryTop() {
    let typography = LocalAppTypography.current
    let color = onBackgroundColor()
    let size = LocalWindowInfo.current.containerSize
    let facts = "window \(LocalWindowClass.current) (\(Int(size.width)) wide)  ·  input \(LocalInputStyle.current)  ·  device \(LocalDeviceKind.current)"
    let side = screenSidePadding()
    Column(Modifier.empty.fillMaxWidth(), spacing: 4) {
        ScreenHeader("Hour Glass", hint: "Glass, type and the parts signing in needs", top: 24)
        BasicText(facts, modifier: Modifier.empty.padding(start: side, end: side),
                  style: typography.labelSmall.copy(color: color.copy(alpha: 0.75)))
    }
}

@Composable
private func GalleryButtons(hazeState: HazeState, clicks: Int, firstRequester: FocusRequester, onClick: @escaping () -> Void,
                            onOpenSheet: @escaping () -> Void) {
    FlowRow(Modifier.empty.fillMaxWidth().padding(horizontal: 4, vertical: 8), horizontalArrangement: .spacedBy(16),
            verticalArrangement: .spacedBy(16)) {
        HourGlassButton("Sign in (\(clicks))", hazeState: hazeState, onClick: onClick,
                        modifier: Modifier.empty.focusRequester(firstRequester))
        HourGlassButton("Open sheet", hazeState: hazeState, onClick: onOpenSheet)
        HourGlassButton("Disabled", hazeState: hazeState, onClick: onClick, enabled: false)
    }
}

@Composable
private func GalleryForm(hazeState: HazeState, name: String, password: String, onName: @escaping (String) -> Void,
                         onPassword: @escaping (String) -> Void) {
    let colors = LocalGlassColors.current
    let typography = LocalAppTypography.current
    HourGlassCard(hazeState: hazeState, modifier: Modifier.empty.widthIn(max: 420).fillMaxWidth(), spacing: 12) {
        BasicText("Add a server", style: typography.titleLarge.copy(color: colors.onGlass))
        BasicText("Fields inside a card don't blur again.", style: typography.bodyMedium.copy(color: colors.onGlass.copy(alpha: 0.85)))
        HourGlassTextField(value: name, onValueChange: onName, label: "Name", placeholder: "Your name")
        HourGlassTextField(value: password, onValueChange: onPassword, label: "Password", placeholder: "Password",
                           errorText: password.isEmpty || password.count >= 4 ? nil : "Too short",
                           visualTransformation: PasswordVisualTransformation(),
                           keyboardOptions: KeyboardOptions(keyboardType: .password))
    }
}

@Composable
private func GalleryAvatars() {
    let color = onBackgroundColor()
    let style = LocalAppTypography.current.labelMedium
    let size: CGFloat = LocalDeviceKind.current == .tv ? 96 : 64
    Row(Modifier.empty.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(8), spacing: 20) {
        for user in galleryUsers {
            key(user) {
                Column(spacing: 8, horizontalAlignment: .center) {
                    Avatar(userId: user, name: user, size: size, onClick: {})
                    BasicText(user, style: style.copy(color: color))
                }
            }
        }
    }
}

@Composable
private func GalleryStatus(hazeState: HazeState) {
    let message = remember { DefaultLoadingPhrases().message(.addServer, accent: .jellyfin, language: .english) }
    Box(Modifier.empty.fillMaxWidth().height(180)) {
        ScreenLoading(message, hazeState: hazeState)
    }
    Box(Modifier.empty.fillMaxWidth().height(120)) {
        ScreenError("The server didn't answer.")
    }
}

@Composable
private func GallerySheet(hazeState: HazeState, onDismiss: @escaping () -> Void) {
    let close = remember { FocusRequester() }
    HourGlassSheet(onDismiss: onDismiss) {
        let colors = LocalGlassColors.current
        let typography = LocalAppTypography.current
        BasicText("A sheet", style: typography.headlineSmall.copy(color: colors.onGlass))
        BasicText("At the side on TV, from the bottom on a phone, in the middle of a wide window.",
                  style: typography.bodyMedium.copy(color: colors.onGlass.copy(alpha: 0.85)))
        HourGlassButton("Close", hazeState: hazeState, onClick: onDismiss, modifier: Modifier.empty.focusRequester(close))
        LaunchedEffect(true) { _ in
            _ = await close.requestWhenReady()
        }
    }
}
