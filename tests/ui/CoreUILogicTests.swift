import CoreUILogic
import XCTest

#if canImport(CoreImage)
import CoreImage
#endif

final class CoreUILogicTests: XCTestCase {
    func testTheFormIsThePhonesInACompactWindowTheTvsOnATvAndTheDesktopsElsewhere() {
        XCTAssertEqual(screenForm(device: .phone, window: .compact), .phone)
        XCTAssertEqual(screenForm(device: .desk, window: .compact), .phone)
        XCTAssertEqual(screenForm(device: .tv, window: .compact), .tv)
        XCTAssertEqual(screenForm(device: .tv, window: .expanded), .tv)
        XCTAssertEqual(screenForm(device: .desk, window: .expanded), .desktop)
        XCTAssertEqual(screenForm(device: .phone, window: .medium), .desktop)
    }

    func testWindowClassFromWidth() {
        XCTAssertEqual(WindowClass(width: 599), .compact)
        XCTAssertEqual(WindowClass(width: 600), .medium)
        XCTAssertEqual(WindowClass(width: 839), .medium)
        XCTAssertEqual(WindowClass(width: 840), .expanded)
    }

    func testAPhoneTurnedSidewaysKeepsThePhonesLayout() {
        XCTAssertEqual(WindowClass(width: 915, height: 412, device: .phone), .compact)
        // a Pixel Fold, folded
        XCTAssertEqual(WindowClass(width: 411, height: 797, device: .phone), .compact)
        // and unfolded
        XCTAssertEqual(WindowClass(width: 841, height: 701, device: .phone), .expanded)
        XCTAssertEqual(WindowClass(width: 915, height: 412, device: .desk), .expanded)
        XCTAssertEqual(WindowClass(width: 960, height: 540, device: .tv), .expanded)
    }

    func testInputStyle() {
        XCTAssertEqual(inputStyle(device: .tv, lastPointer: .mouse), .remote)
        XCTAssertEqual(inputStyle(device: .phone, lastPointer: nil), .touch)
        XCTAssertEqual(inputStyle(device: .desk, lastPointer: nil), .pointer)
        XCTAssertEqual(inputStyle(device: .phone, lastPointer: .mouse), .pointer)
        XCTAssertEqual(inputStyle(device: .desk, lastPointer: .finger), .touch)
    }

    func testSidesAndSheets() {
        XCTAssertEqual(sidePadding(device: .tv, window: .compact), 48)
        XCTAssertEqual(sidePadding(device: .phone, window: .compact), 16)
        XCTAssertEqual(sidePadding(device: .desk, window: .medium), 24)
        XCTAssertEqual(sidePadding(device: .desk, window: .expanded), 32)
        XCTAssertEqual(sheetPlacement(device: .tv, window: .expanded), .side)
        XCTAssertEqual(sheetPlacement(device: .phone, window: .compact), .bottom)
        XCTAssertEqual(sheetPlacement(device: .desk, window: .medium), .side)
        XCTAssertEqual(sheetPlacement(device: .desk, window: .compact), .bottom)
    }

    func testBackButtonOnlyInTheTvStyleWithoutARemote() {
        XCTAssertTrue(showsBackButton(layout: .tv, input: .pointer))
        // A Mac's narrow window: the app's bar and its Back, not the phone's.
        XCTAssertTrue(showsBackButton(layout: .phone, input: .pointer, onButtonsLine: true))
        XCTAssertFalse(showsBackButton(layout: .phone, input: .remote, onButtonsLine: true))
        XCTAssertTrue(showsBackButton(layout: .tv, input: .touch))
        XCTAssertFalse(showsBackButton(layout: .tv, input: .remote))
        for input in [InputStyle.remote, .touch, .pointer] {
            XCTAssertFalse(showsBackButton(layout: .phone, input: input))
        }
    }

    func testTwoLayoutStylesBySize() {
        XCTAssertEqual(layoutStyle(device: .phone, window: .compact), .phone)
        XCTAssertEqual(layoutStyle(device: .desk, window: .compact), .phone)
        XCTAssertEqual(layoutStyle(device: .tv, window: .compact), .tv)
        for device in [DeviceKind.tv, .phone, .desk] {
            XCTAssertEqual(layoutStyle(device: device, window: .medium), .tv)
            XCTAssertEqual(layoutStyle(device: device, window: .expanded), .tv)
        }
    }

    func testTelevisionTypeIsMaterialLessOne() {
        XCTAssertEqual(TextRole.bodyLarge.metrics(for: .tv).size, 15)
        XCTAssertEqual(TextRole.headlineMedium.metrics(for: .tv).size, 27)
        XCTAssertEqual(TextRole.headlineMedium.metrics(for: .tv).lineHeight, 36)
    }

    func testHandTypeIsSmallerButReadable() {
        XCTAssertEqual(TextRole.displayLarge.metrics(for: .phone).size, 34)  // 56 * 0.6
        XCTAssertEqual(TextRole.bodyMedium.metrics(for: .desk).size, 14)  // the floor, not 8
        for role in TextRole.allCases {
            XCTAssertGreaterThanOrEqual(role.metrics(for: .phone).size, 11)
            XCTAssertEqual(role.metrics(for: .phone), role.metrics(for: .desk))
        }
        XCTAssertEqual(TextRole.labelLarge.category, .buttons)
        XCTAssertEqual(TextRole.bodySmall.category, .metadata)
    }

    func testTintAndShadeFollowThePicture() {
        let dark = PictureColors(grid: [UInt32](repeating: 0xFF00_0000, count: 25))
        XCTAssertTrue(dark.isDark)
        XCTAssertEqual(dark.tint(0.2), RGBColor(red: 0.8, green: 0.8, blue: 0.8, alpha: 0.2))
        let light = PictureColors(grid: [UInt32](repeating: 0xFFFF_FFFF, count: 25))
        XCTAssertFalse(light.isDark)
        XCTAssertEqual(light.tint(0.3).red, 0.2, accuracy: 0.0001)
        XCTAssertEqual(light.shade(0.5), RGBColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 0.5))
    }

    func testSamplingBlurringAndColorField() {
        let red: UInt32 = 0xFFFF_0000
        let blue: UInt32 = 0xFF00_00FF
        let halves = PixelImage(
            width: 10,
            height: 10,
            pixels: (0..<100).map { $0 % 10 < 5 ? red : blue },
        )
        let colors = halves.sampleColors()
        XCTAssertEqual(colors.grid[0], red)
        XCTAssertEqual(colors.grid[4], blue)
        let field = colors.colorField(width: 50, height: 30)
        XCTAssertEqual(field.pixels[0], red)
        XCTAssertEqual(field.pixels[49], blue)
        let plain = PixelImage(
            width: 64,
            height: 64,
            pixels: [UInt32](repeating: red, count: 4096),
        )
        let blurred = plain.blurred(radius: 24)
        XCTAssertLessThan(blurred.width, 64)
        XCTAssertTrue(blurred.pixels.allSatisfy { $0 == red })
        XCTAssertEqual(plain.blurred(radius: .nan), plain)
    }

    func testAvatarColorIsTheKotlinApps() {
        // "a".hashCode() is 97, and 97 mod 6 is 1.
        XCTAssertEqual(avatarColorARGB(for: "a"), avatarPalette[1])
        // A hash that overflows into the negative still picks one.
        XCTAssertTrue(avatarPalette.contains(avatarColorARGB(for: "polygenelubricants")))
    }

    func testColorCacheDropsTheOldest() {
        let cache = BackdropColorCache(max: 2)
        let colors = PictureColors(grid: [UInt32](repeating: PictureColors.plain, count: 25))
        cache["one"] = colors
        cache["two"] = colors
        XCTAssertNotNil(cache["one"])
        cache["three"] = colors
        XCTAssertNil(cache["two"])
        XCTAssertNotNil(cache["one"])
    }

    func testLoadingMessage() {
        let phrases = DefaultLoadingPhrases()
        let message = phrases.message(.addServer, accent: .plex, language: .english)
        XCTAssertEqual(message.destination, "Add a server")
        XCTAssertEqual(message.phrases.count, 18)
        XCTAssertEqual(message, phrases.message(.addServer, accent: .plex, language: .english))
    }

    func testQrSizesAndLimit() {
        XCTAssertEqual(QrMatrix("hi")?.size, 21)
        XCTAssertEqual(QrMatrix(String(repeating: "a", count: 213))?.size, 57)
        XCTAssertNil(QrMatrix(String(repeating: "a", count: 214)))
    }

    #if canImport(CoreImage)
    /// Apple's reader reads back what we drew, for each version.
    func testQrIsReadByAScanner() throws {
        let detector = try XCTUnwrap(
            CIDetector(
                ofType: CIDetectorTypeQRCode,
                context: nil,
                options: [CIDetectorAccuracy: CIDetectorAccuracyHigh],
            )
        )
        for length in [5, 20, 40, 60, 80, 100, 120, 150, 180, 210] {
            let text = String(
                ("https://example.test/link?code=" + String(repeating: "Ab3-", count: 60))
                    .prefix(length)
            )
            let matrix = try XCTUnwrap(QrMatrix(text))
            let features = detector.features(in: try image(of: matrix))
            XCTAssertEqual(
                (features.first as? CIQRCodeFeature)?.messageString,
                text,
                "length \(length), size \(matrix.size)",
            )
        }
    }

    private func image(of matrix: QrMatrix) throws -> CIImage {
        let scale = 8
        let margin = 4
        let side = (matrix.size + 2 * margin) * scale
        var bytes = [UInt8](repeating: 255, count: side * side)
        for y in 0..<matrix.size * scale {
            for x in 0..<matrix.size * scale where matrix[x / scale, y / scale] {
                bytes[(y + margin * scale) * side + x + margin * scale] = 0
            }
        }
        let provider = try XCTUnwrap(CGDataProvider(data: Data(bytes) as CFData))
        let picture = try XCTUnwrap(
            CGImage(
                width: side,
                height: side,
                bitsPerComponent: 8,
                bitsPerPixel: 8,
                bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGBitmapInfo(rawValue: 0),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent,
            )
        )
        return CIImage(cgImage: picture)
    }
    #endif
}
