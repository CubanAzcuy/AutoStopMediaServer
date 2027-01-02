import CorePresenter
import CoreUI
import SdkApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The rows' width on a TV, as in the Kotlin app.
private let televisionRowWidth: CGFloat = 460
/// The widest the column gets in a tablet's or computer's window.
private let columnWidth: CGFloat = 560
private let televisionAvatarSize: CGFloat = 28
private let avatarSize: CGFloat = 32
private let iconGap: CGFloat = 10
private let serverIconSize: CGFloat = 20
private let lockSize: CGFloat = 16
private let addServerIconSize: CGFloat = 24

/// Presentational only: every saved account as a row, the one in use first focused (else the
/// first), then Add server.
@Composable
public func AccountsScreen(screen: Screen<AccountsState, AccountsEvent>, onBack: (() -> Void)?) {
    let state = screen.state
    // Its own drawn background: accounts are about servers, so the colours of the last title looked
    // at do not stay. The sheets are inside it, so their glass blurs what is on screen.
    GeometricBackground { hazeState in
        CompositionLocalProvider(LocalHazeState.provides(hazeState)) {
            if let loading = state.loadingMessage {
                ScreenLoading(loading, hazeState: hazeState)
            } else {
                AccountList(
                    state: state,
                    eventSink: screen.eventSink,
                    hazeState: hazeState,
                    onBack: onBack,
                )
            }
            if let prompt = state.pinPrompt {
                PinSheet(
                    prompt.title,
                    message: prompt.message,
                    onEntered: { screen.eventSink(.pinEntered($0)) },
                    onDismiss: { screen.eventSink(.pinCancelled) },
                )
            }
            if let picker = state.timePicker {
                TimeSheet(picker: picker, eventSink: screen.eventSink)
            }
        }
    }
}

/// How long a timed sub account may watch: one line per length, the first focused.
@Composable
private func TimeSheet(picker: TimePicker, eventSink: EventSink<AccountsEvent>) {
    HourGlassSheet(onDismiss: { eventSink(.pinCancelled) }, size: .medium, spacing: 12) {
        let first = remember { FocusRequester() }
        let typography = LocalAppTypography.current
        let ink = LocalGlassColors.current.onGlass
        BasicText(picker.title, style: typography.headlineSmall.copy(color: ink))
        for (index, option) in picker.options.enumerated() {
            key(option.minutes) {
                HourGlassRow(
                    onClick: { eventSink(.timePicked(minutes: option.minutes)) },
                    modifier: index == 0
                        ? Modifier.empty.focusRequester(first).fillMaxWidth()
                        : Modifier.empty.fillMaxWidth(),
                ) { rowInk in
                    BasicText(option.label, style: typography.bodyLarge.copy(color: rowInk))
                }
            }
        }
        LaunchedEffect(picker.title) { _ in _ = await first.requestWhenReady() }
    }
}

/// The header, then the rows on a glass card, all scrolling under Back. TV: at the start, as the
/// Kotlin screen. Narrow: one column. Wider: a column in the middle.
@Composable
private func AccountList(
    state: AccountsState,
    eventSink: EventSink<AccountsEvent>,
    hazeState: HazeState,
    onBack: (() -> Void)?,
) {
    let television = LocalDeviceKind.current == .tv
    let side = screenSidePadding()
    let focused = remember { FocusRequester() }
    let focusIndex = state.rows.firstIndex { $0.signedIn } ?? 0

    LaunchedEffect(state.rows.count) { _ in _ = await focused.requestWhenReady() }

    HeaderPage(
        "Accounts",
        hint: state.notice
            ?? (state.rows.isEmpty
                ? "No servers yet. Add your Jellyfin or Plex server to start." : nil),
        columnWidth: columnWidth,
        hazeState: hazeState,
        onBack: onBack,
        inPhoneStyle: true,
    ) {
        HourGlassCard(
            hazeState: hazeState,
            modifier: television
                ? Modifier.empty.padding(start: 96, bottom: 24).width(televisionRowWidth + 56)
                : Modifier.empty.padding(start: side, end: side, bottom: 24).fillMaxWidth(),
            spacing: 10,
            contentPadding: television ? 28 : 12,
        ) {
            for (index, row) in state.rows.enumerated() {
                key("\(row.baseUrl) \(row.user?.userId ?? "") \(row.subAccount?.id ?? "")") {
                    AccountRowItem(
                        row: row,
                        modifier: index == focusIndex
                            ? Modifier.empty.focusRequester(focused) : .empty,
                    ) {
                        eventSink(
                            .accountClicked(
                                baseUrl: row.baseUrl,
                                userId: row.user?.userId,
                                subAccountId: row.subAccount?.id,
                            )
                        )
                    }
                }
            }
            AddServerRow(
                modifier: state.rows.isEmpty ? Modifier.empty.focusRequester(focused) : .empty
            ) { eventSink(.addServerClicked) }
        }
    }
}

/// Line one: the server's mark and name. Line two: the user's picture and name (or "Sign in").
@Composable
private func AccountRowItem(
    row: AccountRow,
    modifier: Modifier = .empty,
    onClick: @escaping () -> Void,
) {
    let typography = LocalAppTypography.current
    let pictureSize = LocalDeviceKind.current == .tv ? televisionAvatarSize : avatarSize
    HourGlassRow(onClick: onClick, modifier: modifier.fillMaxWidth()) { ink in
        Column(Modifier.empty.fillMaxWidth(), spacing: 8) {
            Row(Modifier.empty.fillMaxWidth(), spacing: iconGap, verticalAlignment: .center) {
                ServerMark(kind: row.kind)
                BasicText(
                    row.serverName,
                    modifier: Modifier.empty.weight(1),
                    style: typography.titleMedium.copy(color: ink),
                    overflow: .ellipsis,
                    maxLines: 1,
                )
                if row.signedIn {
                    BasicText(
                        "Signed in",
                        style: typography.labelMedium.copy(color: ink.copy(alpha: 0.7)),
                        maxLines: 1,
                    )
                }
                if row.locked {
                    LockIcon(
                        size: lockSize,
                        color: ink.copy(alpha: 0.7),
                        contentDescription: "PIN",
                    )
                }
            }
            // Under the server's name: the picture starts where the name does.
            Row(
                Modifier.empty.fillMaxWidth().padding(start: serverIconSize + iconGap),
                spacing: iconGap,
                verticalAlignment: .center,
            ) {
                if let user = row.user, let subAccount = row.subAccount {
                    UserPicture(
                        userId: user.userId,
                        name: subAccount.name,
                        imageUrl: nil,
                        size: pictureSize,
                    )
                    BasicText(
                        subAccount.name,
                        style: typography.bodyLarge.copy(color: ink),
                        maxLines: 1,
                    )
                    BasicText(
                        subAccount.ageLabel,
                        modifier: Modifier.empty.weight(1),
                        style: typography.labelMedium.copy(color: ink.copy(alpha: 0.7)),
                        overflow: .ellipsis,
                        maxLines: 1,
                    )
                } else if let user = row.user {
                    UserPicture(
                        userId: user.userId,
                        name: user.name,
                        imageUrl: user.imageUrl,
                        size: pictureSize,
                    )
                    BasicText(
                        user.name,
                        style: typography.bodyLarge.copy(color: ink),
                        overflow: .ellipsis,
                        maxLines: 1,
                    )
                } else {
                    // As large as a picture, so "Sign in" lines up with the names.
                    PlusIcon(size: pictureSize, color: ink)
                    BasicText("Sign in", style: typography.bodyLarge.copy(color: ink))
                }
            }
        }
    }
}

/// The last row: Add server (the setup flow).
@Composable
private func AddServerRow(modifier: Modifier = .empty, onClick: @escaping () -> Void) {
    let typography = LocalAppTypography.current
    HourGlassRow(onClick: onClick, modifier: modifier.fillMaxWidth()) { ink in
        Row(spacing: iconGap, verticalAlignment: .center) {
            PlusIcon(size: addServerIconSize, color: ink)
            BasicText("Add server", style: typography.titleMedium.copy(color: ink))
        }
    }
}

/// The user's initial on their colour, and their picture over it: a picture that is missing or does
/// not load leaves the initial.
@Composable
private func UserPicture(userId: String, name: String, imageUrl: String?, size: CGFloat) {
    Box(
        Modifier.empty.size(size).clip(.circle).background(avatarColorFor(userId)),
        contentAlignment: .center,
    ) {
        BasicText(
            String(name.prefix(1)).uppercased(),
            style: LocalAppTypography.current.labelLarge.copy(color: Color(0xFFFF_FFFF)),
        )
        if let imageUrl {
            RemoteImage(
                imageUrl,
                contentDescription: nil,
                modifier: Modifier.empty.fillMaxSize(),
                fill: nil,
            )
        }
    }
}

@Composable
private func ServerMark(kind: ServerKind) {
    switch kind {
        case .jellyfin: JellyfinLogo(size: serverIconSize, contentDescription: "Jellyfin")
        case .plex: PlexLogo(size: serverIconSize, contentDescription: "Plex")
    }
}
