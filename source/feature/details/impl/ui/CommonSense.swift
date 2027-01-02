import CoreStorageApi
import CoreUI
import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformGlass
import SwiftMultiplatformRuntime

/// Ratings and content levels are out of this many.
private let scale = 5

private let factsShape = Shape.rounded(8)

/// The facts line: the logos (TV-Y, 4K, HDR…), then once there's a review the Common Sense mark
/// with its age ("✓ 6+") as the last logo, then the text ("2006 · Animation"). The line is
/// focusable (a faint highlight, like the description): OK opens the breakdown, or with no review
/// yet, the sheet for linking its Common Sense page by hand. Without one it's plain text.
@Composable
func FactsLine(
    _ info: MovieItemInfo,
    review: CommonSenseReview?,
    ownAge: Int?,
    modifier: Modifier = .empty,
    onCommonSense: @escaping () -> Void,
) {
    let source = remember { MutableInteractionSource() }
    let lit = isLit(source)
    // The description's focus look: a faint highlight, the text unchanged.
    FactsRow(
        info,
        review: review,
        ownAge: ownAge,
        modifier:
            modifier
            .clip(factsShape)
            .background(lit ? Color(1, 1, 1, 0.12) : Color(1, 1, 1, 0))
            .clickable(
                interactionSource: source,
                indication: pressIndication(),
                onClick: onCommonSense,
            ),
    )
}

/// The facts: logos, then the age badge (always last of the logos), then the text. Just drawn. A
/// phone's is two lines if it has to be.
@Composable
func FactsRow(
    _ info: MovieItemInfo,
    review: CommonSenseReview?,
    ownAge: Int?,
    modifier: Modifier = .empty,
) {
    let ink = onBackgroundColor()
    let height: CGFloat = LocalDeviceKind.current == .tv ? 22 : 18
    let style = LocalAppTypography.current.labelLarge.copy(color: ink)
    if LocalLayoutStyle.current == .phone {
        Column(modifier.padding(vertical: 5), spacing: 8) {
            Row(horizontalArrangement: .spacedBy(8), verticalAlignment: .center) {
                MediaBadgeRow(info.badges, height: height)
                AgeBadge(review, ownAge: ownAge, ink: ink)
            }
            if !info.facts.isEmpty {
                BasicText(info.facts, style: style, overflow: .ellipsis, maxLines: 2)
            }
        }
    } else {
        Row(
            modifier.padding(horizontal: 10, vertical: 5),
            horizontalArrangement: .spacedBy(8),
            verticalAlignment: .center,
        ) {
            MediaBadgeRow(info.badges, height: height)
            AgeBadge(review, ownAge: ownAge, ink: ink)
            if !info.facts.isEmpty {
                BasicText(info.facts, style: style, overflow: .ellipsis, maxLines: 1)
            }
        }
    }
}

/// The mark and the age the title suits from ("6+"): your own age when you've set one (the mark in
/// red), else Common Sense's (green; just the mark when the review gives no age). Nothing without
/// either.
@Composable
func AgeBadge(_ review: CommonSenseReview?, ownAge: Int?, ink: Color) {
    if review != nil || ownAge != nil {
        let age = ownAge ?? review?.ageRecommendation
        Row(horizontalArrangement: .spacedBy(6), verticalAlignment: .center) {
            CommonSenseMark(
                size: LocalDeviceKind.current == .tv ? 22 : 18,
                checkColor: ink,
                ringColor: ownAge != nil ? ownAgeRed : commonSenseGreen,
            )
            if let age {
                BasicText("\(age)+", style: LocalAppTypography.current.labelLarge.copy(color: ink))
            }
        }
    }
}

/// The breakdown: age, verdict, the three ratings, then how much of each content area. Back closes.
@Composable
func CommonSenseSheet(_ review: CommonSenseReview, onDismiss: @escaping () -> Void) {
    HourGlassSheet(onDismiss: onDismiss) {
        let ink = LocalGlassColors.current.onGlass
        let typography = LocalAppTypography.current
        let focus = remember { FocusRequester() }
        let scroll = rememberScrollState()
        let height = LocalWindowInfo.current.containerSize.height
        BasicText("Common Sense Media", style: typography.headlineSmall.copy(color: ink))
        BasicText(
            headlineOf(review),
            style: typography.titleMedium.copy(color: ink.copy(alpha: 0.85)),
        )
        Spacer(Modifier.empty.height(12))
        // Focusable and scrolled by Up and Down: somewhere for focus to be, and the D-pad reaches
        // the end.
        Column(
            Modifier.empty.fillMaxWidth().heightIn(max: height * 0.65).focusRequester(focus)
                .dpadScrollable(scroll),
            spacing: 8,
        ) {
            if let verdict = review.verdict {
                BasicText(verdict, style: typography.bodyLarge.copy(color: ink))
            }
            Spacer(Modifier.empty.height(4))
            if let rating = review.overallRating { LevelLine("Common Sense rating", rating) }
            if let rating = review.parentsSay { LevelLine("Parents say", rating) }
            if let rating = review.kidsSay { LevelLine("Kids say", rating) }
            if !review.contentAreas.isEmpty {
                Spacer(Modifier.empty.height(8))
                BasicText(
                    "WHAT'S IN IT",
                    style: typography.labelLarge.copy(color: ink.copy(alpha: 0.7)),
                )
                for area in review.contentAreas {
                    key(area.area) { LevelLine(label(area.area), area.level) }
                }
            }
        }
        LaunchedEffect(runOnce) { _ in _ = await focus.requestWhenReady() }
    }
}

/// "Age 6+ · PG · 2019".
private func headlineOf(_ review: CommonSenseReview) -> String {
    [
        review.ageRecommendation.map { "Age \($0)+" }, review.officialRating,
        review.year.map(String.init),
    ]
    .compactMap { $0 }.joined(separator: " · ")
}

/// A label and `level` of `scale` as filled dots.
@Composable
private func LevelLine(_ label: String, _ level: Int) {
    let ink = LocalGlassColors.current.onGlass
    Row(verticalAlignment: .center) {
        BasicText(
            label,
            modifier: Modifier.empty.width(LocalDeviceKind.current == .tv ? 220 : 180),
            style: LocalAppTypography.current.bodyMedium.copy(color: ink),
        )
        Row(horizontalArrangement: .spacedBy(5)) {
            for dot in 0..<scale {
                key(dot) {
                    Box(
                        Modifier.empty.size(10)
                            .background(dot < level ? ink : ink.copy(alpha: 0.2), shape: .circle)
                    ) {}
                }
            }
        }
    }
}

private func label(_ area: ContentArea) -> String {
    switch area {
        case .positiveMessages: "Positive messages"
        case .positiveRoleModels: "Positive role models"
        case .diverseRepresentations: "Diverse representations"
        case .violence: "Violence & scariness"
        case .sex: "Sex, romance & nudity"
        case .language: "Language"
        case .consumerism: "Products & purchases"
        case .drinkingDrugsSmoking: "Drinking, drugs & smoking"
    }
}

/// Linking the title's Common Sense page by hand (when the sync couldn't find it): the address,
/// starting from the likeliest page, and Look up. Back closes.
@Composable
func LinkPageSheet(
    _ address: String,
    notice: String?,
    onAddressChange: @escaping (String) -> Void,
    onLookUp: @escaping () -> Void,
    onClose: @escaping () -> Void,
) {
    AddressSheet(
        title: "Common Sense Media",
        message: "Not rated yet. Find its review on commonsensemedia.org and enter the address.",
        address: address,
        label: "Review address",
        submitLabel: "Look up",
        notice: notice,
        onAddressChange: onAddressChange,
        onSubmit: onLookUp,
        onDismiss: onClose,
    )
}
