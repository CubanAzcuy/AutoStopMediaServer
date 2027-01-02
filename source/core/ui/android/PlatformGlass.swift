import Android

/// Haze's glass needs the shaders of Android 13. Below that (the SHIELD) glass is a blurred copy of
/// the background picture.
let liveGlassSupported = android_get_device_api_level() >= 33
