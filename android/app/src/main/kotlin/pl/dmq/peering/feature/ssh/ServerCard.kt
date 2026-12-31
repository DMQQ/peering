package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Hub
import androidx.compose.material.icons.outlined.SubdirectoryArrowRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pl.dmq.peering.R
import pl.dmq.peering.feature.terminal.TerminalGlyphs
import pl.dmq.peering.ssh.model.SshHost
import pl.dmq.peering.ssh.session.SshPhase
import pl.dmq.peering.ssh.session.SshShellPanel
import pl.dmq.peering.ui.kit.AppIcons
import pl.dmq.peering.ui.kit.PrimaryButton
import pl.dmq.peering.ui.kit.TonalButton
import pl.dmq.peering.ui.kit.pressable
import pl.dmq.peering.ui.theme.PanelShape
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText
import pl.dmq.peering.ui.theme.PillShape
import pl.dmq.peering.ui.theme.peeringShapes

/**
 * A server drawn as a Mac's card is: its picture, its name, then what can be done with it. [phase] is its running
 * shell's, or null with none; [open] returns to that shell when there is one.
 */
@Composable
internal fun ServerCard(
    host: SshHost,
    preview: List<String>,
    phase: SshPhase?,
    open: (SshShellPanel?) -> Unit,
    menu: @Composable () -> Unit,
) {
    val fill = if (phase is SshPhase.Ended) PeeringColors.danger else PeeringColors.accent
    Box(
        Modifier.fillMaxWidth().clip(peeringShapes.large)
            .background(if (phase == null) Color.White.copy(alpha = 0.07f) else fill.copy(alpha = 0.28f)),
    ) {
        Face(host, preview, phase, fill, Modifier.pressable({ open(null) }, scale = 0.98f))
        Box(Modifier.align(Alignment.TopEnd).padding(16.dp)) { menu() }
        Row(Modifier.align(Alignment.BottomCenter).padding(10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Shortcut(R.string.ssh_card_shell, TerminalGlyphs.terminal, Modifier.weight(1f)) { open(null) }
            Shortcut(R.string.terminal_dock_files, Icons.Outlined.Folder, Modifier.weight(1f)) { open(SshShellPanel.FILES) }
            Shortcut(R.string.terminal_dock_ports, Icons.Outlined.Hub, Modifier.weight(1f)) { open(SshShellPanel.PORTS) }
        }
    }
}

@Composable
private fun Face(host: SshHost, preview: List<String>, phase: SshPhase?, fill: Color, modifier: Modifier) {
    Column(modifier.fillMaxWidth().padding(10.dp).padding(bottom = 56.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        TerminalPicture(preview, locked = host.lock.isLocked)
        Column(Modifier.padding(horizontal = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(host.displayName, style = PeeringText.display(size = 22f), color = PeeringColors.ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
                val tint = when (phase) {
                    SshPhase.Connecting -> PeeringColors.caution
                    SshPhase.Live -> PeeringColors.added
                    is SshPhase.Ended -> PeeringColors.danger
                    null -> Color.White.copy(alpha = 0.3f)
                }
                Box(Modifier.size(8.dp).background(tint, CircleShape))
                Text(host.detail, style = PeeringText.caption.copy(fontFamily = FontFamily.Monospace), color = PeeringColors.muted, maxLines = 1)
            }
            if (phase != null) StatusCapsule(phase, fill)
        }
    }
}

@Composable
private fun StatusCapsule(phase: SshPhase, fill: Color) {
    val words = if (phase == SshPhase.Connecting) R.string.ssh_card_connecting else R.string.ssh_card_open
    Row(
        Modifier.padding(top = 8.dp).background(fill, PillShape).padding(horizontal = 14.dp, vertical = 9.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(if (phase is SshPhase.Ended) AppIcons.warning else Icons.Outlined.SubdirectoryArrowRight, null, tint = Color.White, modifier = Modifier.size(16.dp))
        Text(stringResource(words), style = PeeringText.subheadlineSemibold, color = Color.White)
    }
}

@Composable
private fun Shortcut(title: Int, icon: ImageVector, modifier: Modifier, onClick: () -> Unit) {
    TonalButton(onClick, modifier.height(44.dp)) {
        Icon(icon, null, Modifier.padding(end = 6.dp).size(16.dp))
        Text(stringResource(title), maxLines = 1)
    }
}

/** The server's picture, as a Mac's card shows its desktop: the last lines of its shell. */
@Composable
internal fun TerminalPicture(lines: List<String>, locked: Boolean = false) {
    Column(
        Modifier.fillMaxWidth().heightIn(min = 124.dp).background(Color.Black.copy(alpha = 0.6f), PanelShape).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            repeat(3) { Box(Modifier.size(9.dp).background(Color.White.copy(alpha = 0.18f), CircleShape)) }
        }
        if (locked) {
            Column(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(AppIcons.encrypted, null, tint = PeeringColors.muted, modifier = Modifier.size(28.dp))
                Text(stringResource(R.string.ssh_locked), style = PeeringText.footnote, color = PeeringColors.muted, textAlign = TextAlign.Center)
            }
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                lines.forEach {
                    Text(it, color = Color.White.copy(alpha = 0.75f), fontSize = 11.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

/** The one button of the empty card, and of the empty state's way in. */
@Composable
internal fun AddServerButton(onAdd: () -> Unit) {
    PrimaryButton(onAdd) {
        Icon(TerminalGlyphs.add, null, Modifier.padding(end = 8.dp).size(18.dp))
        Text(stringResource(R.string.ssh_add))
    }
}
