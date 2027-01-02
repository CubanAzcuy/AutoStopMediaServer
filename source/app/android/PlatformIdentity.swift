import Android

/// A television and a phone run the same build; the build's characteristics say which.
func platformName() -> String {
    systemProperty("ro.build.characteristics").split(separator: ",").contains("tv")
        ? "Android TV" : "Android"
}

/// The model, as a server's dashboard shows it.
func platformDeviceName() -> String {
    let model = systemProperty("ro.product.model")
    return model.isEmpty ? "Android device" : model
}

private func systemProperty(_ name: String) -> String {
    var value = [CChar](repeating: 0, count: 92)  // PROP_VALUE_MAX
    let length = Int(__system_property_get(name, &value))
    return String(
        decoding: value.prefix(max(length, 0)).map { UInt8(bitPattern: $0) },
        as: UTF8.self,
    )
}
