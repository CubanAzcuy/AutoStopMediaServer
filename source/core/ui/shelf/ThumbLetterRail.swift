import CoreUILogic
import SwiftMultiplatform
import SwiftMultiplatformRuntime

// The A–Z rail for a finger, at the right edge of a phone's list: touch a letter or slide along it,
// and the list jumps there, with the letter shown large beside the thumb.

/// The rail's width, which the list leaves free.
public let thumbRailWidth: CGFloat = 24
private let bubbleSize: CGFloat = 56
private let railShape = Shape.rounded(12)

/// What the gesture needs to know, as the screen last had it. Kept outside the composition: the
/// finger reads it while moving.
private final class ThumbPlaces {
    var letters: LetterIndex = [:]
    var onJump: (Int) -> Void = { _ in }
    var last = -1
}

/// Every one of `railLetters`, spread over the height given. A touch or slide calls `onJump` with
/// the list index that letter starts at.
@Composable
public func ThumbLetterRail(
    _ letters: LetterIndex,
    onJump: @escaping (Int) -> Void,
    modifier: Modifier = .empty,
) {
    let ink = rememberOnBackgroundColor()
    let places = remember { ThumbPlaces() }
    places.letters = letters
    places.onJump = onJump
    // The letter under the thumb; -1: not touched.
    let held = remember { mutableStateOf(-1) }
    Box(modifier.width(thumbRailWidth + bubbleSize + 8).fillMaxHeight()) {
        let touched = held.value
        if touched >= 0 {
            LetterBubble(touched, modifier: Modifier.empty.align(.centerStart))
        }
        Column(
            Modifier.empty.align(.centerEnd).width(thumbRailWidth).fillMaxHeight()
                .clip(railShape)
                .background(
                    touched >= 0 ? Color(0, 0, 0, 0.45) : Color(0, 0, 0, 0),
                    shape: railShape,
                )
                .followsThumb(places: places, held: held)
                .semantics { $0.contentDescription = "Letters" },
            horizontalAlignment: .center,
        ) {
            for letter in railLetters {
                key(String(letter)) {
                    RailLetter(
                        letter,
                        ink: ink,
                        hasItems: letters[letter]?.hasItems == true,
                        modifier: Modifier.empty.weight(1).fillMaxWidth(),
                    )
                }
            }
        }
    }
}

/// The letter under the thumb, big, beside the rail.
@Composable
private func LetterBubble(_ touched: Int, modifier: Modifier = .empty) {
    Box(
        modifier.size(bubbleSize).clip(.circle).background(Color(0, 0, 0, 0.7)),
        contentAlignment: .center,
    ) {
        BasicText(
            String(railLetters[touched]),
            style: LocalAppTypography.current.headlineMedium.copy(color: Color(1, 1, 1)),
        )
    }
}

@Composable
private func RailLetter(
    _ letter: Character,
    ink: ReadState<Color>,
    hasItems: Bool,
    modifier: Modifier = .empty,
) {
    Box(modifier, contentAlignment: .center) {
        BasicText(
            String(letter),
            style: LocalAppTypography.current.labelSmall,
            maxLines: 1,
            color: { ink.value.copy(alpha: hasItems ? 1 : 0.35) },
        )
    }
}

extension Modifier {
    /// The rail takes each finger that goes down on it.
    fileprivate func followsThumb(places: ThumbPlaces, held: MutableState<Int>) -> Modifier {
        pointerInput("thumb-rail") { input in
            input.claimGestures(.vertical)
            try await input.awaitEachGesture { gesture in
                try await followThumb(
                    input: input,
                    gesture: gesture,
                    places: places,
                    held: held,
                )
            }
        }
    }
}

/// One finger on the rail, from down to up.
@PointerInputActor
private func followThumb(
    input: PointerInputScope,
    gesture: AwaitPointerEventScope,
    places: ThumbPlaces,
    held: MutableState<Int>,
) async throws {
    let first = try await gesture.awaitFirstDown(requireUnconsumed: false)
    first.consume()
    let down = first.position.y / max(input.size.height, 1)
    onMainActor { jump(to: down, places: places, held: held) }
    while true {
        let event = try await gesture.awaitPointerEvent()
        guard let change = event.changes.first(where: { $0.id == first.id }), change.pressed else {
            break
        }
        change.consume()
        let across = change.position.y / max(input.size.height, 1)
        onMainActor { jump(to: across, places: places, held: held) }
    }
    onMainActor {
        places.last = -1
        held.value = -1
    }
}

/// `part`: how far down the rail the finger is, 0 to 1.
@MainActor
private func jump(to part: CGFloat, places: ThumbPlaces, held: MutableState<Int>) {
    let index = min(max(Int(part * CGFloat(railLetters.count)), 0), railLetters.count - 1)
    held.value = index
    if index == places.last { return }
    places.last = index
    if let start = places.letters[railLetters[index]] { places.onJump(start.index) }
}
