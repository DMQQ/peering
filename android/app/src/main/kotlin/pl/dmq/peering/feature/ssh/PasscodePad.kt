package pl.dmq.peering.feature.ssh

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Backspace
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.unit.sp
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ssh.store.SshPasscodeStore
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

private const val DELETE = "<"
private val KEY_SIZE = 68.dp
private val KEYS = listOf(listOf("1", "2", "3"), listOf("4", "5", "6"), listOf("7", "8", "9"), listOf("", "0", DELETE))

/**
 * Six dots and a number pad. [onComplete] gets the digits when the sixth is typed. Giving [resetKey] a new value
 * clears the digits, so a wrong or mismatched entry starts clean. [rejected] paints the dots and [prompt] red.
 */
@Composable
internal fun PasscodePad(prompt: String, resetKey: Any?, onComplete: (String) -> Unit, modifier: Modifier = Modifier, rejected: Boolean = false) {
    var digits by remember(resetKey) { mutableStateOf("") }
    val haptic = LocalHapticFeedback.current
    fun press(key: String) {
        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        if (key == DELETE) {
            digits = digits.dropLast(1)
            return
        }
        if (digits.length >= SshPasscodeStore.LENGTH) return
        digits += key
        if (digits.length == SshPasscodeStore.LENGTH) onComplete(digits)
    }
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Dots(digits.length, rejected && digits.isEmpty())
        Text(prompt, style = PeeringText.caption, color = if (rejected) PeeringColors.danger else PeeringColors.muted, textAlign = TextAlign.Center)
        KEYS.forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(22.dp)) {
                row.forEach { key -> Key(key, ::press) }
            }
        }
    }
}

@Composable
private fun Dots(filled: Int, rejected: Boolean) {
    val ink = if (rejected) PeeringColors.danger else PeeringColors.ink
    Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        repeat(SshPasscodeStore.LENGTH) { index ->
            Box(
                Modifier.size(14.dp).border(1.5.dp, if (rejected) ink else ink.copy(alpha = 0.35f), CircleShape)
                    .background(if (index < filled) ink else Color.Transparent, CircleShape),
            )
        }
    }
}

@Composable
private fun Key(key: String, onPress: (String) -> Unit) {
    if (key.isEmpty()) return Spacer(Modifier.size(KEY_SIZE))
    val label = if (key == DELETE) stringResource(R.string.ssh_unlock_delete) else key
    Box(
        Modifier.size(KEY_SIZE).clip(CircleShape).background(if (key == DELETE) Color.Transparent else PeeringColors.surface)
            .tappable({ onPress(key) }),
        contentAlignment = Alignment.Center,
    ) {
        if (key == DELETE) {
            Icon(Icons.AutoMirrored.Outlined.Backspace, label, Modifier.size(22.dp), tint = PeeringColors.ink)
        } else {
            Text(key, style = PeeringText.title3.copy(fontSize = 28.sp, lineHeight = 34.sp), color = PeeringColors.ink)
        }
    }
}
