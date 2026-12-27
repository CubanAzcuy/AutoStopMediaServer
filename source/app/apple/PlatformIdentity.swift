func platformName() -> String {
    #if os(tvOS)
    "tvOS"
    #elseif os(macOS) || targetEnvironment(macCatalyst)
    "macOS"
    #else
    "iOS"
    #endif
}

/// A kind of device, not the owner's name for theirs.
func platformDeviceName() -> String {
    #if os(tvOS)
    "Apple TV"
    #elseif os(macOS) || targetEnvironment(macCatalyst)
    "Mac"
    #else
    "iPhone or iPad"
    #endif
}
