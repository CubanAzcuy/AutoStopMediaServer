package gives.robert.lgtv.ui

import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel

/**
 * A QR code for [data] as a [width] × [height] pixel image: [foreground] squares on [background],
 * with a quiet border of [margin] squares (scanners need at least 1; 2 is safer from across a room).
 *
 * ```
 * val image = qrCodeImage("http://192.168.0.20:8096/web/#/quickconnect", width = 512, height = 512)
 * Image(image, contentDescription = "Scan to open Quick Connect", filterQuality = FilterQuality.None)
 * ```
 *
 * Generating takes a few milliseconds; call it once per [data] (e.g. in `remember`), not every frame.
 * Keep it dark-on-light: many phone scanners can't read inverted codes.
 */
fun qrCodeImage(
    data: String,
    width: Int,
    height: Int,
    foreground: Color = Color.Black,
    background: Color = Color.White,
    margin: Int = 2,
): ImageBitmap {
    val hints = mapOf(
        EncodeHintType.MARGIN to margin,
        // M recovers ~15% damage: a good balance of robustness and size for a URL.
        EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M,
        EncodeHintType.CHARACTER_SET to "UTF-8",
    )
    val matrix = QRCodeWriter().encode(data, BarcodeFormat.QR_CODE, width, height, hints)
    val dark = foreground.toArgb()
    val light = background.toArgb()
    val pixels = IntArray(matrix.width * matrix.height) { index ->
        if (matrix.get(index % matrix.width, index / matrix.width)) dark else light
    }
    return Bitmap.createBitmap(pixels, matrix.width, matrix.height, Bitmap.Config.ARGB_8888).asImageBitmap()
}

/** A [size] square QR code for [data], drawn sharp (no smoothing between squares). */
@Composable
fun QrCode(
    data: String,
    modifier: Modifier = Modifier,
    size: Dp = 200.dp,
    contentDescription: String? = "QR code",
) {
    val sizePx = with(LocalDensity.current) { size.roundToPx() }
    val image = remember(data, sizePx) { qrCodeImage(data, sizePx, sizePx) }
    Image(
        bitmap = image,
        contentDescription = contentDescription,
        modifier = modifier.size(size),
        filterQuality = FilterQuality.None,
    )
}
