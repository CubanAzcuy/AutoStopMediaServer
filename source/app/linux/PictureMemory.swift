import SwiftMultiplatform
import SwiftMultiplatformHttp
import SwiftMultiplatformRuntime
import TileCore

// Pictures as Tile does them here: its own transport and memory size. The signatures of
// `android/PictureMemory.swift`.

func platformPictureMemoryBytes() -> Int? { nil }

func platformPictureNetwork(_ http: any HttpClient) -> any NetworkClient { PlatformNetworkClient() }

@Composable
func TrimsPicturesWhenShort() {}
