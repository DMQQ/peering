package pl.dmq.peering.feature.terminal

import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import pl.dmq.peering.feature.remote.SoftKeyboardEdit
import pl.dmq.peering.session.terminal.ShellTyping

/**
 * A hidden field that feeds the soft and hardware keyboards straight into the shell, with no correction or
 * suggestions. [onDismissed] reports the keyboard being put away by the system.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ShellKeyboard(shown: Boolean, typing: ShellTyping, onDismissed: () -> Unit) {
    val focus = remember { FocusRequester() }
    val keyboard = LocalSoftwareKeyboardController.current
    var field by remember { mutableStateOf(emptyField()) }
    val visible = WindowInsets.isImeVisible
    var wasVisible by remember { mutableStateOf(false) }

    LaunchedEffect(shown) {
        if (shown) {
            focus.requestFocus()
            keyboard?.show()
        } else {
            keyboard?.hide()
            wasVisible = false
        }
    }
    LaunchedEffect(visible) {
        if (!visible && wasVisible && shown) onDismissed()
        wasVisible = visible
    }
    BasicTextField(
        value = field,
        onValueChange = { next ->
            val diff = SoftKeyboardEdit.between(field.text, next.text)
            repeat(diff.deleted) { typing.delete() }
            typing.type(diff.appended)
            field = if (next.composition != null) next else emptyField()
        },
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false),
        modifier = Modifier.size(1.dp).alpha(0f).focusRequester(focus).onPreviewKeyEvent { typing.take(it) },
    )
}

private fun emptyField() = TextFieldValue(SoftKeyboardEdit.SENTINEL, selection = TextRange(SoftKeyboardEdit.SENTINEL.length))

private fun ShellTyping.take(event: KeyEvent): Boolean {
    if (event.type != KeyEventType.KeyDown) return false
    val native = event.nativeKeyEvent
    val code = native.getUnicodeChar(native.metaState and (android.view.KeyEvent.META_SHIFT_MASK or android.view.KeyEvent.META_CAPS_LOCK_ON))
    val characters = if (code > 0) String(Character.toChars(code)) else ""
    return hardwareKey(native.keyCode, characters, native.isCtrlPressed, native.isAltPressed, native.isMetaPressed)
}
