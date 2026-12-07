package gives.robert.lgtv.ui.glass

import gives.robert.lgtv.sdk.api.server.ServerKind

/**
 * The background colours for each server type, so a screen about one server looks like it:
 * Jellyfin keeps the app's purple, Plex gets grey to black with Plex's yellows and oranges.
 */
fun ServerKind.palette(): GeometricPalette = when (this) {
    ServerKind.JELLYFIN -> GeometricPalette.Purple
    ServerKind.PLEX -> GeometricPalette.Plex
}
