/// A PIN is up to four digits.
public let galleryPinLength = 4

/// What the PIN field keeps of what was typed.
public func galleryPinDigits(_ typed: String) -> String {
    String(typed.filter(\.isNumber).prefix(galleryPinLength))
}

/// The PIN field's error: nothing while it is empty or complete.
public func galleryPinError(_ pin: String) -> String? {
    (1..<galleryPinLength).contains(pin.count) ? "PINs are 4 digits" : nil
}
