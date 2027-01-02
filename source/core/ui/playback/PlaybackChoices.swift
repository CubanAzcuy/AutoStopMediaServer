import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

private let chipShape = Shape.rounded(8)
private let chipIconSize: CGFloat = 16
private let chipLockSize: CGFloat = 14

/// What will play as a row of small dark chips, like a player's info strip: `4K HDR10 (HEVC)` `🔈
/// English (DTS 5.1)` `▭ Off`. OK on a chip calls `onOpen` with its setting (open
/// `PlaybackOptionsSheet` for it). A chip with nothing else to pick (one audio track, one version)
/// shows a lock and isn't focusable.
@Composable
public func PlaybackChips(
    _ choices: PlaybackChoices,
    onOpen: @escaping (PlaybackSetting) -> Void,
    modifier: Modifier = .empty,
) {
    Row(modifier, horizontalArrangement: .spacedBy(10), verticalAlignment: .center) {
        for setting in choices.settings {
            if let choice = choices[setting], let selected = choice.selected {
                key(setting) {
                    PlaybackChip(
                        setting,
                        text: selected.short,
                        changeable: choice.changeable,
                        onClick: { onOpen(setting) },
                    )
                }
            }
        }
    }
}

/// One chip: the platform's own small button (`PlatformChipButton`), else the app's dark one.
@Composable
private func PlaybackChip(
    _ setting: PlaybackSetting,
    text: String,
    changeable: Bool,
    onClick: @escaping () -> Void,
) {
    PlatformChipButton(
        onClick: onClick,
        enabled: changeable,
        content: { ink in
            ChipContent(setting, text: text, changeable: changeable, ink: ink)
        },
    ) { placed in
        OwnPlaybackChip(
            setting,
            text: text,
            changeable: changeable,
            modifier: placed,
            onClick: onClick,
        )
    }
}

@Composable
private func OwnPlaybackChip(
    _ setting: PlaybackSetting,
    text: String,
    changeable: Bool,
    modifier: Modifier = .empty,
    onClick: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source) && changeable
    let ink = lit ? Color(0xFF00_0000) : Color(0xFFFF_FFFF)
    Row(
        modifier
            .clip(chipShape)
            .background(lit ? Color(0xFFFF_FFFF) : Color(0, 0, 0, 0.55))
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                enabled: changeable,
                role: .button,
                onClick: onClick,
            )
            .padding(horizontal: 10, vertical: 5),
        verticalAlignment: .center,
    ) {
        ChipContent(setting, text: text, changeable: changeable, ink: ink)
    }
}

/// A chip's icon, the pick, and a lock where there's nothing else to pick. In a `Row`.
@Composable
private func ChipContent(_ setting: PlaybackSetting, text: String, changeable: Bool, ink: Color) {
    Row(spacing: 6, verticalAlignment: .center) {
        PlaybackIcon(setting, size: chipIconSize, color: ink)
        // A long name gives way to the other chips.
        BasicText(
            text,
            modifier: Modifier.empty.widthIn(max: 320),
            style: LocalAppTypography.current.labelLarge.copy(color: ink),
            overflow: .ellipsis,
            maxLines: 1,
        )
        if !changeable {
            LockIcon(
                size: chipLockSize,
                color: ink.copy(alpha: 0.7),
                contentDescription: "Only one",
            )
        }
    }
}

/// What will play, one line per setting: its name, the pick and its details, and a › when there's
/// something else to pick. OK on a line calls `onOpen` with its setting: open
/// `PlaybackOptionsSheet` for it.
@Composable
public func PlaybackSummary(
    _ choices: PlaybackChoices,
    onOpen: @escaping (PlaybackSetting) -> Void,
    modifier: Modifier = .empty,
) {
    Column(modifier, spacing: 4) {
        for setting in choices.settings {
            if let choice = choices[setting] {
                key(setting) {
                    ChoiceLine(
                        name: playbackTitle(setting),
                        value: choice.selected?.short ?? "—",
                        detail: choice.selected?.detail,
                        onClick: choice.changeable ? { onOpen(setting) } : nil,
                    )
                }
            }
        }
    }
}

/// The options for `setting` in a sheet, the picked one ticked and focused first. OK picks one
/// (`onSelect`, by id) and closes; Back closes. Show it while something is being picked.
@Composable
public func PlaybackOptionsSheet(
    _ setting: PlaybackSetting,
    _ choices: PlaybackChoices,
    onSelect: @escaping (String?) -> Void,
    onDismiss: @escaping () -> Void,
) {
    if let choice = choices[setting] {
        HourGlassSheet(onDismiss: onDismiss) {
            BasicText(
                playbackTitle(setting),
                style: LocalAppTypography.current.headlineSmall.copy(
                    color: LocalGlassColors.current.onGlass
                ),
            )
            Spacer(Modifier.empty.height(16))
            OptionList(choice) { id in
                onSelect(id)
                onDismiss()
            }
        }
    }
}

/// `choice`'s options, the picked one focused when it appears. The sheet scrolls them, and to the
/// focused one.
@Composable
private func OptionList(_ choice: PlaybackChoice, onPicked: @escaping (String?) -> Void) {
    let pickedFocus = remember { FocusRequester() }
    let pickedIndex = max(choice.options.firstIndex { $0.id == choice.selectedId } ?? 0, 0)
    Column(Modifier.empty.fillMaxWidth(), spacing: 4) {
        for (index, option) in choice.options.enumerated() {
            key(option.id ?? "\u{0}off") {
                let spare = remember { FocusRequester() }
                // The chip's wording ("4K Dolby Vision P7 (HEVC)"), so the options match what's
                // shown.
                ChoiceLine(
                    name: nil,
                    value: option.short,
                    detail: option.detail,
                    onClick: { onPicked(option.id) },
                    modifier: Modifier.empty.focusRequester(
                        index == pickedIndex ? pickedFocus : spare
                    ),
                    picked: option.id == choice.selectedId,
                )
            }
        }
    }
    LaunchedEffect(choice.selectedId ?? "") { _ in _ = await pickedFocus.requestWhenReady() }
}

/// The setting's name, as shown.
private func playbackTitle(_ setting: PlaybackSetting) -> String {
    switch setting {
        case .version: "Version"
        case .audio: "Audio"
        case .subtitles: "Subtitles"
    }
}
