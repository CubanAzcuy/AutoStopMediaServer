/// Muted colours that read well behind white text on the glass: violet, teal, rose, slate blue,
/// olive, amber.
public let avatarPalette: [UInt32] = [
    0xFF5B_4B8A, 0xFF2F_6F7E, 0xFF8A_4B5B, 0xFF4B_6B8A, 0xFF6B_7A3A, 0xFF8A_6A3A,
]

/// The colour behind a user's initial when they have no picture, 0xAARRGGBB: the same user always
/// gets the same one, and the same one as in the Kotlin app.
public func avatarColorARGB(for userId: String) -> UInt32 {
    // Java's String.hashCode.
    let hash = userId.utf16.reduce(Int32(0)) { $0 &* 31 &+ Int32($1) }
    let count = Int32(avatarPalette.count)
    return avatarPalette[Int((hash % count + count) % count)]
}
