import CoreUILogic

/// The option after the picked one, round to the first, for a key that steps through a choice; nil
/// when the choice can't change.
public func nextOption(_ choice: PlaybackChoice) -> PlaybackOption? {
    guard choice.changeable else { return nil }
    let at = choice.options.firstIndex { $0.id == choice.selectedId } ?? -1
    return choice.options[(at + 1) % choice.options.count]
}
