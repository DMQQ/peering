package pl.dmq.peering.feature.pairing

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.PI
import kotlin.math.sin
import kotlinx.coroutines.delay
import pl.dmq.peering.R
import pl.dmq.peering.session.pairing.PairingCodeEditing
import pl.dmq.peering.ui.kit.tappable
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.kit.RowShape
import pl.dmq.peering.ui.kit.rowSurface

/** One character kept in the hidden field, so that a delete has something to remove. */
private const val PLACEHOLDER = "•"

/**
 * Six boxes over one invisible field. Any filled box can be tapped and retyped, and a paste replaces all of them.
 * [onComplete] gets the digits whenever an edit leaves all six filled. A wrong answer ([attempts] rising with [wrong])
 * shakes the row in the danger colour until the next edit. The keyboard waits out the step's own transition.
 */
@Composable
internal fun PairingCodeCells(attempts: Int, wrong: Boolean, onComplete: (String) -> Unit, modifier: Modifier = Modifier) {
    var text by rememberSaveable { mutableStateOf("") }
    var selected by rememberSaveable { mutableIntStateOf(0) }
    var showsWrong by remember { mutableStateOf(false) }
    var focused by remember { mutableStateOf(false) }
    val focus = remember { FocusRequester() }
    val keyboard = LocalSoftwareKeyboardController.current
    val haptics = LocalHapticFeedback.current
    val shake = remember { Animatable(0f) }

    fun apply(next: PairingCodeEditing) {
        showsWrong = false
        val changed = next.text != text
        text = next.text
        selected = next.selected
        if (changed && next.text.length == PairingCodeEditing.COUNT) onComplete(next.text)
    }

    LaunchedEffect(Unit) {
        delay(KEYBOARD_DELAY_MS)
        focus.requestFocus()
    }
    LaunchedEffect(attempts) {
        if (!wrong) return@LaunchedEffect
        showsWrong = true
        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
        focus.requestFocus()
        shake.snapTo(0f)
        shake.animateTo(1f, tween(SHAKE_MS, easing = LinearEasing))
    }

    val label = stringResource(R.string.pairing_code_cells_label)
    Box(modifier.fillMaxWidth().offset(x = (SHAKE_DP * sin(shake.value * PI * 4)).dp)) {
        Row(
            Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = "$label $text" },
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            repeat(PairingCodeEditing.COUNT) { index ->
                val tap = Modifier.weight(1f).tappable({
                    apply(PairingCodeEditing(text, selected).select(index))
                    focus.requestFocus()
                    keyboard?.show()
                })
                Cell(text.getOrNull(index)?.toString().orEmpty(), focused && !showsWrong && index == selected, showsWrong, tap)
            }
        }
        HiddenKeys(
            onDelete = { apply(PairingCodeEditing(text, selected).deleteBackward()) },
            onDigits = { digits ->
                val editing = PairingCodeEditing(text, selected)
                apply(if (digits.length > 1) editing.replace(digits) else editing.type(digits.first()))
            },
            modifier = Modifier.focusRequester(focus).onFocusChanged { focused = it.isFocused },
        )
    }
}

/** A field that only catches keystrokes: it always holds the placeholder, so more is typing and less is a delete. */
@Composable
private fun HiddenKeys(onDelete: () -> Unit, onDigits: (String) -> Unit, modifier: Modifier) {
    val resting = TextFieldValue(PLACEHOLDER, TextRange(PLACEHOLDER.length))
    BasicTextField(
        value = resting,
        onValueChange = { next ->
            val digits = next.text.replace(PLACEHOLDER, "").filter(Char::isDigit)
            when {
                next.text.isEmpty() -> onDelete()
                digits.isNotEmpty() -> onDigits(digits)
            }
        },
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
        textStyle = TextStyle(color = Color.Transparent),
        cursorBrush = SolidColor(Color.Transparent),
        modifier = modifier.size(1.dp),
    )
}

@Composable
private fun Cell(text: String, current: Boolean, wrong: Boolean, modifier: Modifier) {
    val ring = when {
        wrong -> PeeringColors.danger
        current -> PeeringColors.accent
        else -> Color.Transparent
    }
    Box(modifier.height(60.dp).rowSurface().border(1.5.dp, ring, RowShape), contentAlignment = Alignment.Center) {
        Text(
            text = text,
            style = MaterialTheme.typography.headlineMedium.copy(fontFamily = FontFamily.Monospace, fontWeight = FontWeight.SemiBold, fontSize = 28.sp),
            color = if (wrong) PeeringColors.danger else PeeringColors.ink,
        )
    }
}

private const val KEYBOARD_DELAY_MS = 450L
private const val SHAKE_MS = 400
private const val SHAKE_DP = 9.0
