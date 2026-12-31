package pl.dmq.peering.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import pl.dmq.peering.R
import pl.dmq.peering.feature.stage.WallpaperFiles
import pl.dmq.peering.session.hosts.ComputerFrame
import pl.dmq.peering.ui.kit.computer.ComputerLayout
import pl.dmq.peering.ui.kit.computer.ComputerPainter
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * The pictures of a widget, drawn here because RemoteViews has no gradient, blur or clip of its own. Every bitmap is
 * drawn at no more than [MAX_DENSITY], since all of them count against the widget's memory limit.
 */
internal object MacBitmaps {
    private const val MAX_DENSITY = 2f
    private const val MAX_WALLPAPER_PIXELS = 720
    private const val BASE_WIDTH = 1.14f
    private const val BLURRED_WIDTH = 24

    fun density(context: Context): Float = context.resources.displayMetrics.density.coerceAtMost(MAX_DENSITY)

    /** The Mac's last desktop picture, small; null when it never sent one. */
    fun wallpaper(context: Context, hostId: String?, maxPixels: Int = MAX_WALLPAPER_PIXELS): Bitmap? {
        val bytes = hostId?.let { WallpaperFiles.inCache(context.cacheDir).read(it) } ?: return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val longest = max(bounds.outWidth, bounds.outHeight)
        if (longest <= 0) return null
        var sample = 1
        while (longest / (sample * 2) >= maxPixels) sample *= 2
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    /** A small [frame] showing [wallpaper], as wide as a MacBook whose lid is [widthDp] wide; grey while the computer sleeps. */
    fun figure(context: Context, wallpaper: Bitmap?, widthDp: Float, asleep: Boolean, frame: ComputerFrame): Bitmap {
        val density = density(context)
        return if (frame == ComputerFrame.MacBook) macBook(density, wallpaper, widthDp, asleep) else otherComputer(frame, density, wallpaper, widthDp, asleep)
    }

    private fun otherComputer(frame: ComputerFrame, density: Float, wallpaper: Bitmap?, widthDp: Float, asleep: Boolean): Bitmap {
        val width = widthDp * density * BASE_WIDTH
        val unit = width / ComputerLayout.CANVAS_WIDTH
        val bitmap = Bitmap.createBitmap(width.roundToInt(), (ComputerLayout.CANVAS_HEIGHT * unit).roundToInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val body = canvas.saveLayerAlpha(null, alpha(if (asleep) 0.5f else 1f))
        ComputerPainter(canvas).paint(frame, width)
        canvas.restoreToCount(body)
        if (frame.hasScreen) {
            val focus = ComputerLayout.of(frame, ComputerLayout.MACBOOK_SCREEN_WIDTH * unit).focus
            screen(canvas, RectF(focus.left, focus.top, focus.right, focus.bottom), 1.2f * unit, wallpaper, asleep)
        }
        return bitmap
    }

    private fun macBook(density: Float, wallpaper: Bitmap?, widthDp: Float, asleep: Boolean): Bitmap {
        val lid = widthDp * density
        val bezel = max(2 * density, lid * 0.025f)
        val screenWidth = lid - bezel * 2
        val lidHeight = screenWidth / 1.6f + bezel * 2
        val baseHeight = max(3 * density, lid * 0.045f)
        val width = lid * BASE_WIDTH
        val bitmap = Bitmap.createBitmap(width.roundToInt(), (lidHeight + baseHeight).roundToInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val left = (width - lid) / 2
        val shell = rounded(RectF(left, 0f, left + lid, lidHeight), lid * 0.06f, lid * 0.02f)
        canvas.drawPath(shell, fill(Color.BLACK))
        val screen = RectF(left + bezel, bezel, left + bezel + screenWidth, lidHeight - bezel)
        screen(canvas, screen, lid * 0.02f, wallpaper, asleep)
        canvas.drawPath(shell, fill(white(0.18f)).apply { style = Paint.Style.STROKE; strokeWidth = 0.75f * density })
        val base = RectF(0f, lidHeight, width, lidHeight + baseHeight)
        val metal = fill(Color.WHITE).apply {
            shader = LinearGradient(0f, base.top, 0f, base.bottom, grey(0.78f), grey(0.42f), Shader.TileMode.CLAMP)
        }
        canvas.drawPath(rounded(base, 0f, lid * 0.04f), metal)
        return bitmap
    }

    /**
     * The wallpaper behind a widget: as a photo darkened toward the text, or blurred into light behind a drawn Mac.
     * Null without one, where the widget keeps its flat near-black.
     */
    fun backdrop(context: Context, wallpaper: Bitmap?, ambient: Boolean, asleep: Boolean, widthDp: Float, heightDp: Float): Bitmap? {
        wallpaper ?: return null
        val density = if (ambient) 1f else density(context)
        val width = (widthDp * density).roundToInt().coerceAtLeast(1)
        val height = (heightDp * density).roundToInt().coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(context.getColor(R.color.widget_container))
        val picture = if (ambient) blurred(wallpaper) else wallpaper
        val paint = Paint(Paint.FILTER_BITMAP_FLAG)
        if (asleep) {
            paint.colorFilter = saturation(0.15f)
            paint.alpha = alpha(0.6f)
        }
        canvas.drawBitmap(picture, null, filling(picture, width, height, if (ambient) 1.2f else 1f), paint)
        if (ambient) canvas.drawColor(black(0.55f)) else shade(canvas, width, height)
        return bitmap
    }

    private fun shade(canvas: Canvas, width: Int, height: Int) {
        val gradient = LinearGradient(
            0f, 0f, 0f, height.toFloat(),
            intArrayOf(black(0.1f), black(0.3f), black(0.82f)), floatArrayOf(0f, 0.4f, 1f), Shader.TileMode.CLAMP,
        )
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), Paint().apply { shader = gradient })
    }

    private fun screen(canvas: Canvas, rect: RectF, corner: Float, wallpaper: Bitmap?, asleep: Boolean) {
        canvas.save()
        canvas.clipPath(Path().apply { addRoundRect(rect, corner, corner, Path.Direction.CW) })
        if (wallpaper == null) {
            val empty = LinearGradient(0f, rect.top, 0f, rect.bottom, white(0.16f), white(0.04f), Shader.TileMode.CLAMP)
            canvas.drawRect(rect, fill(Color.WHITE).apply { shader = empty })
        } else {
            val paint = Paint(Paint.FILTER_BITMAP_FLAG)
            if (asleep) {
                paint.colorFilter = saturation(0f)
                paint.alpha = alpha(0.5f)
            }
            val target = filling(wallpaper, rect.width().roundToInt(), rect.height().roundToInt(), 1f)
            target.offset(rect.left, rect.top)
            canvas.drawBitmap(wallpaper, null, target, paint)
        }
        canvas.restore()
    }

    /** Where [picture] goes to cover a [width] by [height] area, centred. */
    private fun filling(picture: Bitmap, width: Int, height: Int, zoom: Float): RectF {
        val scale = max(width.toFloat() / picture.width, height.toFloat() / picture.height) * zoom
        val drawnWidth = picture.width * scale
        val drawnHeight = picture.height * scale
        val left = (width - drawnWidth) / 2
        val top = (height - drawnHeight) / 2
        return RectF(left, top, left + drawnWidth, top + drawnHeight)
    }

    /** Shrunk to a few pixels and drawn large again, which reads as a blur. */
    private fun blurred(picture: Bitmap): Bitmap {
        val height = (BLURRED_WIDTH * picture.height / picture.width).coerceAtLeast(1)
        return Bitmap.createScaledBitmap(picture, BLURRED_WIDTH, height, true)
    }

    private fun rounded(rect: RectF, top: Float, bottom: Float): Path = Path().apply {
        addRoundRect(rect, floatArrayOf(top, top, top, top, bottom, bottom, bottom, bottom), Path.Direction.CW)
    }

    private fun fill(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    private fun saturation(amount: Float) = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(amount) })

    private fun alpha(opacity: Float) = (opacity * 255).roundToInt()

    private fun white(opacity: Float) = Color.argb(alpha(opacity), 255, 255, 255)

    private fun black(opacity: Float) = Color.argb(alpha(opacity), 0, 0, 0)

    private fun grey(level: Float) = Color.rgb(alpha(level), alpha(level), alpha(level))
}
