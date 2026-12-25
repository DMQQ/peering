package pl.dmq.peering.widget

import android.content.Context
import android.graphics.Bitmap

internal data class MacRow(
    val mac: KnownComputer,
    val status: MacWidgetStatus,
    val wallpaper: Bitmap?,
    val waitingChats: Int,
    val workingChats: Int,
)

/** What the Your Macs widget draws: the paired Macs, most recent first, as many as a large widget has room for. */
internal data class MacsModel(val macs: List<MacRow>, val nowMillis: Long) {
    companion object {
        private const val SHOWN = 5
        private const val ROW_WALLPAPER_PIXELS = 160

        fun load(context: Context, quick: QuickConnectSnapshot, agents: AgentsSnapshot, nowMillis: Long): MacsModel {
            val rows = quick.computers.take(SHOWN).mapIndexed { index, mac ->
                val chats = agents.chats.filter { it.hostId == mac.id }
                MacRow(
                    mac = mac,
                    status = quick.status(mac),
                    wallpaper = if (index == 0) {
                        MacBitmaps.wallpaper(context, mac.id)
                    } else {
                        MacBitmaps.wallpaper(context, mac.id, ROW_WALLPAPER_PIXELS)
                    },
                    waitingChats = chats.count { it.tone == AgentChatTone.NEEDS_YOU },
                    workingChats = chats.count { it.tone == AgentChatTone.WORKING },
                )
            }
            return MacsModel(rows, nowMillis)
        }
    }
}
