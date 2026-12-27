import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Every reusable part on one page, to look at them on each kind of device. It moves to a feature of its own later.
@Composable
func Gallery() {
    let backdrop = remember { Backdrop() }
    CompositionLocalProvider(LocalBackdrop.provides(backdrop)) {
        BackdropBackground { hazeState in
            // The sheets blur the page they open over.
            CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
                GalleryShell(hazeState: hazeState)
            }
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
private let galleryIcons: [CircleIcon] = [.menu, .previous, .playPause, .next, .search, .mic, .settings, .home, .movies, .shows, .person]
private let gallerySections: [(String, CircleIcon)] = [("Home", .home), ("Movies", .movies), ("Shows", .shows), ("Parts", .settings)]

private let galleryTitles = ["The Long Harbour", "Paper Lanterns", "Copper Sky", "A Very Long Title That Will Not Fit on One Line", "Night Ferry",
                             "Orchard Road", "Salt and Iron", "The Quiet Hour", "Winter Kites", "Blue Meridian", "Small Engines", "Lighthouse",
                             "Red Orchard", "The Cartographer", "Glass River", "Summer Static", "Ninth Floor", "Harvest Moon"]

private func galleryCards(_ prefix: String) -> [ShelfCard] {
    galleryTitles.enumerated().map { index, title in
        ShelfCard(id: "\(prefix)\(index)", title: title, subtitle: index % 3 == 0 ? "S1 · E\(index + 1)" : "20\(10 + index)",
                  facts: "1992 · PG · 1h 52m · 4K", overview: "A made-up story about a town by the sea, and the people who keep its lamps lit.",
                  length: index % 4 == 0 ? "22 min" : nil, progress: index % 3 == 0 ? 0.35 : nil, watched: index % 5 == 1,
                  available: index != 7)
    }
}

/// The signed-in app's shape with made-up titles: the tabs at the bottom of a phone and at the top elsewhere, over the content.
@Composable
private func GalleryShell(hazeState: HazeState) {
    let section = remember { mutableStateOf(0) }
    let phone = LocalLayoutStyle.current == .phone
    let tabs = gallerySections.enumerated().map { TabItem(key: $0.offset, label: $0.element.0, icon: $0.element.1, selected: section.value == $0.offset) }
    let top: CGFloat = phone ? glassTopBarHeight() : tabBarHeight()
    let bottom: CGFloat = phone ? glassTabBarHeight() : 0
    Box(Modifier.empty.fillMaxSize()) {
        Box(Modifier.empty.fillMaxSize().glassSource(hazeState, zIndex: 1)) {
            key(section.value) {
                switch section.value {
                case 0: GalleryHome(top: top, bottom: bottom)
                case 1: GalleryGrid(prefix: "movie", top: top, bottom: bottom)
                case 2: GalleryGrid(prefix: "show", top: top, bottom: bottom)
                default: GalleryPage(hazeState: hazeState, top: top, bottom: bottom)
                }
            }
        }
        if phone {
            GlassTopBar(gallerySections[section.value].0, hazeState: hazeState, modifier: Modifier.empty.align(.topCenter), end: {
                Avatar(userId: "Alex", name: "Alex", size: 36, onClick: {})
            })
            GlassTabBar(tabs, hazeState: hazeState, onClick: { section.value = $0.key }, modifier: Modifier.empty.align(.bottomCenter))
        } else {
            TabBar(tabs, hazeState: hazeState, onClick: { section.value = $0.key }, end: {
                Avatar(userId: "Alex", name: "Alex", size: 40, onClick: {})
            })
        }
    }
}

@Composable
private func GalleryHome(top: CGFloat, bottom: CGFloat) {
    let scroll = rememberScrollState()
    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll).padding(top: top + 8, bottom: bottom + 16), spacing: 8) {
        SpotlightRow(galleryCards("spot"), onClick: { _ in })
        WideShelf("Continue watching", galleryCards("continue"), onClick: { _ in })
        PosterShelf("Recently added", galleryCards("recent"), onClick: { _ in })
        PeopleRow("Cast", galleryUsers.map { PersonCardItem(id: $0, name: $0, role: "Director") }, onClick: { _ in })
        StillRow("Chapters", (1...6).map { StillCardItem(id: "\($0)", title: "Chapter \($0)", subtitle: "12:34") }, onClick: { _ in })
    }
}

@Composable
private func GalleryGrid(prefix: String, top: CGFloat, bottom: CGFloat) {
    let side = screenSidePadding()
    PosterGrid(galleryCards(prefix), onClick: { _ in },
               contentPadding: EdgeInsets(left: side, top: top + 16, right: side, bottom: bottom + 16))
}

@Composable
private func GalleryPage(hazeState: HazeState, top: CGFloat, bottom: CGFloat) {
    let state = remember { mutableStateOf(GalleryState()) }
    let first = remember { FocusRequester() }
    let scroll = rememberScrollState()
    let side = screenSidePadding()
    let gallery = state.value

    LaunchedEffect(true) { _ in
        _ = await first.requestWhenReady()
    }

    Column(Modifier.empty.fillMaxSize().verticalScroll(scroll).padding(top: top, bottom: bottom), spacing: 20) {
        GalleryTop()
        GalleryIcons(hazeState: hazeState)
        Column(Modifier.empty.fillMaxWidth().padding(start: side, end: side, bottom: 32), spacing: 20) {
            ToggleGroup(galleryTabs.enumerated().map { Toggle(label: $0.element, key: $0.offset, selected: gallery.tab == $0.offset) },
                        hazeState: hazeState, onClick: { toggle in state.value.tab = toggle.key })
            GalleryButtons(hazeState: hazeState, clicks: gallery.clicks, firstRequester: first,
                           onClick: { state.value.clicks += 1 }, onOpenSheet: { state.value.sheetOpen = true })
            GalleryForm(hazeState: hazeState, name: gallery.name, password: gallery.password,
                        onName: { state.value.name = $0 }, onPassword: { state.value.password = $0 })
            GalleryParts(hazeState: hazeState)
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
private func GalleryIcons(hazeState: HazeState) {
    let color = onBackgroundColor()
    Row(Modifier.empty.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal: screenSidePadding(), vertical: 8), spacing: 16) {
        for (index, icon) in galleryIcons.enumerated() {
            key(index) {
                Glyph(icon, size: 24, color: color)
            }
        }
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
    HourGlassSheet(onDismiss: onDismiss, spacing: 12) {
        let colors = LocalGlassColors.current
        let typography = LocalAppTypography.current
        BasicText("A sheet", style: typography.headlineSmall.copy(color: colors.onGlass))
        BasicText("At the side in the TV style, from the bottom in the phone style.",
                  style: typography.bodyMedium.copy(color: colors.onGlass.copy(alpha: 0.85)))
        HourGlassButton("Close", hazeState: hazeState, onClick: onDismiss, modifier: Modifier.empty.focusRequester(close))
        LaunchedEffect(true) { _ in
            _ = await close.requestWhenReady()
        }
    }
}
