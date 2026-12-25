package pl.dmq.peering.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import androidx.core.content.ContextCompat
import pl.dmq.peering.R
import kotlin.math.roundToInt

/** An agent's mark: its colour and glyph, or for Claude its own icon. */
internal enum class WidgetAgent(val color: Int, val glyph: Int) {
    CLAUDE(0xFFD97857.toInt(), 0),
    CODEX(0xFF0FA380.toInt(), R.drawable.ic_agent_codex),
    OPENCODE(0xFF6B6B75.toInt(), R.drawable.ic_agent_opencode),
    OTHER(0xFF4D4D54.toInt(), R.drawable.ic_agent_other),
    ;

    val title: String? get() = when (this) {
        CLAUDE -> "Claude Code"
        CODEX -> "Codex"
        OPENCODE -> "OpenCode"
        OTHER -> null
    }

    companion object {
        fun of(agentId: String): WidgetAgent = entries.firstOrNull { it.name.equals(agentId, ignoreCase = true) } ?: OTHER
    }
}

/** The tiles and plan bars of the agent widgets, drawn as bitmaps: RemoteViews cannot layer or clip them. */
internal object AgentBitmaps {
    /** The state badge hangs this far off the tile's corner, as a share of the tile. */
    const val OVERHANG = 0.12f

    /** The agent's mark on its colour, with the chat's state in the corner. */
    fun stateTile(context: Context, agentId: String, tone: AgentChatTone, sizeDp: Int): Bitmap {
        val size = sizeDp * MacBitmaps.density(context)
        val full = (size * (1 + OVERHANG)).roundToInt()
        val bitmap = Bitmap.createBitmap(full, full, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        mark(context, canvas, WidgetAgent.of(agentId), size)
        badge(context, canvas, tone, size)
        return bitmap
    }

    /** The agent's glyph on a quiet tile, for a row that only ever lists chats waiting. */
    fun quietTile(context: Context, agentId: String, sizeDp: Int): Bitmap {
        val size = (sizeDp * MacBitmaps.density(context)).roundToInt()
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val agent = WidgetAgent.of(agentId)
        val shape = RectF(0f, 0f, size.toFloat(), size.toFloat())
        canvas.drawRoundRect(shape, size * 0.286f, size * 0.286f, fill(Color.argb(26, 255, 255, 255)))
        glyph(context, canvas, if (agent.glyph == 0) R.drawable.ic_widget_agents else agent.glyph, size / 2f, size * 0.42f)
        return bitmap
    }

    /** Done steps bright, the one in hand in the state's colour, the rest faint; a long plan is one bar. */
    fun plan(context: Context, done: Int, total: Int, current: Int, widthDp: Int): Bitmap {
        val density = MacBitmaps.density(context)
        val width = widthDp * density
        val segmented = total <= MAX_SEGMENTS
        val height = (if (segmented) 7 else 4) * density
        val bitmap = Bitmap.createBitmap(width.roundToInt().coerceAtLeast(1), height.roundToInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val filled = Color.argb(217, 255, 255, 255)
        val track = Color.argb(36, 255, 255, 255)
        fun capsule(left: Float, right: Float, color: Int) =
            canvas.drawRoundRect(RectF(left, 0f, right, height), height / 2, height / 2, fill(color))
        if (!segmented) {
            capsule(0f, width, track)
            capsule(0f, width * done / total, filled)
            return bitmap
        }
        val gap = 4 * density
        val segment = (width - gap * (total - 1)) / total
        repeat(total) { index ->
            val color = when {
                index < done -> filled
                index == done -> current and 0x00FFFFFF or (0xE6 shl 24)
                else -> track
            }
            capsule(index * (segment + gap), index * (segment + gap) + segment, color)
        }
        return bitmap
    }

    private fun mark(context: Context, canvas: Canvas, agent: WidgetAgent, size: Float) {
        val shape = RectF(0f, 0f, size, size)
        val corner = size * 0.3f
        if (agent == WidgetAgent.CLAUDE) {
            val art = BitmapFactory.decodeResource(context.resources, R.drawable.agent_claude) ?: return
            val layer = canvas.saveLayer(shape, null)
            canvas.drawRoundRect(shape, corner, corner, fill(Color.WHITE))
            val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            paint.xfermode = android.graphics.PorterDuffXfermode(android.graphics.PorterDuff.Mode.SRC_IN)
            canvas.drawBitmap(art, null, shape, paint)
            canvas.restoreToCount(layer)
        } else {
            canvas.drawRoundRect(shape, corner, corner, fill(agent.color))
            glyph(context, canvas, agent.glyph, size / 2, size * 0.6f)
        }
    }

    private fun badge(context: Context, canvas: Canvas, tone: AgentChatTone, size: Float) {
        val radius = size * 0.21f
        val center = size * (1 + OVERHANG) - radius
        val color = when (tone) {
            AgentChatTone.NEEDS_YOU -> context.getColor(R.color.widget_state_blue)
            AgentChatTone.FAILED -> context.getColor(R.color.widget_failed)
            AgentChatTone.WORKING, AgentChatTone.FINISHED -> Color.rgb(61, 61, 61)
        }
        val symbol = when (tone) {
            AgentChatTone.NEEDS_YOU -> R.drawable.ic_widget_hand
            AgentChatTone.FAILED -> R.drawable.ic_widget_exclamation
            AgentChatTone.FINISHED -> R.drawable.ic_widget_check
            AgentChatTone.WORKING -> R.drawable.ic_widget_ellipsis
        }
        canvas.drawCircle(center, center, radius, fill(context.getColor(R.color.widget_container)))
        canvas.drawCircle(center, center, radius - 1.5f * MacBitmaps.density(context), fill(color))
        glyph(context, canvas, symbol, center, size * 0.24f)
    }

    private fun glyph(context: Context, canvas: Canvas, drawable: Int, center: Float, side: Float) {
        val picture = ContextCompat.getDrawable(context, drawable)?.mutate() ?: return
        val start = (center - side / 2).roundToInt()
        picture.bounds = Rect(start, start, start + side.roundToInt(), start + side.roundToInt())
        picture.draw(canvas)
    }

    private fun fill(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }

    private const val MAX_SEGMENTS = 14
}
