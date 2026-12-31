package pl.dmq.peering.widget

import android.content.Context
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import pl.dmq.peering.R

/** The badge in the corner of an agent's tile. Its colour is read beside the symbol, which stands in the middle. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "xxhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class StateBadgeTest {
    private val context: Context get() = RuntimeEnvironment.getApplication()

    private fun badgeColor(tone: AgentChatTone): Int {
        val tile = AgentBitmaps.stateTile(context, "codex", tone, 40)
        val radius = tile.width / 1.12f * 0.21f
        val center = tile.width - radius
        return tile.getPixel((center + radius * 0.75f).toInt(), center.toInt())
    }

    @Test
    fun `a finished chat has the blue badge a waiting one has, and a working one does not`() {
        val blue = context.getColor(R.color.widget_state_blue)
        assertEquals(blue, badgeColor(AgentChatTone.NEEDS_YOU))
        assertEquals(blue, badgeColor(AgentChatTone.FINISHED))
        assertEquals(android.graphics.Color.rgb(61, 61, 61), badgeColor(AgentChatTone.WORKING))
    }
}
