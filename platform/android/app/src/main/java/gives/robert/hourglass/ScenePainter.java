package gives.robert.hourglass;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RadialGradient;
import android.graphics.Shader;
import android.os.Handler;
import android.os.Looper;
import android.os.Process;
import android.util.Log;

import java.util.StringTokenizer;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.function.Consumer;

/**
 * Draws the background's picture away from the main thread (on a SHIELD it takes about 250 ms). The library's own canvas into a picture
 * only works on the main thread. What to draw comes from Swift (`ScenePaintScript`): numbers separated by spaces, places in pixels.
 */
public final class ScenePainter {
    private static final ExecutorService painting = Executors.newSingleThreadExecutor();

    private ScenePainter() {}

    /** `done` gets the picture, or null when it couldn't be drawn, on the main thread. */
    public static void paint(String script, int width, int height, Consumer<Bitmap> done) {
        painting.execute(() -> {
            Process.setThreadPriority(Process.THREAD_PRIORITY_DEFAULT);
            Bitmap picture = null;
            try {
                picture = draw(script, width, height);
            } catch (RuntimeException | OutOfMemoryError failure) {
                Log.e("ScenePainter", "Couldn't draw the background", failure);
            }
            Bitmap drawn = picture;
            new Handler(Looper.getMainLooper()).post(() -> done.accept(drawn));
        });
    }

    private static Bitmap draw(String script, int width, int height) {
        Bitmap picture = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(picture);
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.DITHER_FLAG | Paint.FILTER_BITMAP_FLAG);
        Path path = new Path();
        StringTokenizer words = new StringTokenizer(script, " ");
        while (words.hasMoreTokens()) {
            switch (words.nextToken()) {
                case "linear": {
                    float x0 = number(words), y0 = number(words), x1 = number(words), y1 = number(words);
                    int[] colors = {color(words), color(words), color(words)};
                    paint.setStyle(Paint.Style.FILL);
                    paint.setColor(0xFF000000);
                    paint.setShader(new LinearGradient(x0, y0, x1, y1, colors, new float[] {0, 0.5f, 1}, Shader.TileMode.CLAMP));
                    canvas.drawRect(0, 0, width, height, paint);
                    paint.setShader(null);
                    break;
                }
                case "glow": {
                    float x = number(words), y = number(words), radius = number(words);
                    int[] colors = {color(words), color(words)};
                    paint.setStyle(Paint.Style.FILL);
                    paint.setColor(0xFF000000);
                    paint.setShader(new RadialGradient(x, y, Math.max(radius, 0.01f), colors, new float[] {0, 1}, Shader.TileMode.CLAMP));
                    canvas.drawRoundRect(x - radius, y - radius, x + radius, y + radius, radius, radius, paint);
                    paint.setShader(null);
                    break;
                }
                case "turn": {
                    float x = number(words), y = number(words), degrees = number(words), backX = number(words), backY = number(words);
                    canvas.save();
                    canvas.translate(x, y);
                    canvas.rotate(degrees);
                    canvas.translate(backX, backY);
                    break;
                }
                case "back":
                    canvas.restore();
                    break;
                case "rect": {
                    float left = number(words), top = number(words), right = number(words), bottom = number(words);
                    float radius = number(words), stroke = number(words);
                    paint.setColor(color(words));
                    if (stroke > 0) {
                        paint.setStyle(Paint.Style.STROKE);
                        paint.setStrokeWidth(stroke);
                        paint.setStrokeCap(Paint.Cap.BUTT);
                        left += stroke / 2;
                        top += stroke / 2;
                        right -= stroke / 2;
                        bottom -= stroke / 2;
                    } else {
                        paint.setStyle(Paint.Style.FILL);
                    }
                    float corner = stroke > 0 ? Math.max(radius - stroke / 2, 0) : radius;
                    if (radius > 0) canvas.drawRoundRect(left, top, right, bottom, corner, corner, paint);
                    else canvas.drawRect(left, top, right, bottom, paint);
                    break;
                }
                case "path": {
                    float stroke = number(words);
                    paint.setColor(color(words));
                    paint.setStyle(stroke > 0 ? Paint.Style.STROKE : Paint.Style.FILL);
                    if (stroke > 0) paint.setStrokeWidth(stroke);
                    paint.setStrokeCap(Paint.Cap.BUTT);
                    int corners = Integer.parseInt(words.nextToken());
                    path.rewind();
                    for (int corner = 0; corner < corners; corner++) {
                        float x = number(words), y = number(words);
                        if (corner == 0) path.moveTo(x, y);
                        else path.lineTo(x, y);
                    }
                    path.close();
                    canvas.drawPath(path, paint);
                    break;
                }
                default:
                    throw new IllegalArgumentException("Not a drawing word");
            }
        }
        return picture;
    }

    private static float number(StringTokenizer words) {
        return Float.parseFloat(words.nextToken());
    }

    private static int color(StringTokenizer words) {
        return Integer.parseInt(words.nextToken());
    }
}
