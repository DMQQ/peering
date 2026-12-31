package pl.dmq.peering.ui.kit

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BackHand
import androidx.compose.material.icons.outlined.Bedtime
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.unit.dp
import androidx.compose.material.icons.filled.Shield
import androidx.compose.material.icons.automirrored.outlined.Backspace
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.outlined.KeyboardReturn
import androidx.compose.material.icons.automirrored.outlined.KeyboardTab
import androidx.compose.material.icons.filled.Keyboard
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.CardGiftcard
import androidx.compose.material.icons.outlined.ConfirmationNumber
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.Dashboard
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material.icons.outlined.SkipNext
import androidx.compose.material.icons.outlined.SkipPrevious
import androidx.compose.material.icons.outlined.VolumeDown
import androidx.compose.material.icons.outlined.VolumeOff
import androidx.compose.material.icons.outlined.VolumeUp
import androidx.compose.material.icons.outlined.AspectRatio
import androidx.compose.material.icons.outlined.BrightnessLow
import androidx.compose.material.icons.outlined.Cancel
import androidx.compose.material.icons.outlined.ContentPaste
import androidx.compose.material.icons.outlined.ExpandLess
import androidx.compose.material.icons.outlined.FilterNone
import androidx.compose.material.icons.outlined.Fullscreen
import androidx.compose.material.icons.outlined.FullscreenExit
import androidx.compose.material.icons.outlined.HighlightOff
import androidx.compose.material.icons.outlined.History
import androidx.compose.material.icons.outlined.Key
import androidx.compose.material.icons.outlined.KeyboardArrowDown
import androidx.compose.material.icons.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.KeyboardArrowUp
import androidx.compose.material.icons.outlined.KeyboardHide
import androidx.compose.material.icons.outlined.LightMode
import androidx.compose.material.icons.outlined.Mail
import androidx.compose.material.icons.outlined.Mic
import androidx.compose.material.icons.outlined.MicOff
import androidx.compose.material.icons.outlined.OpenWith
import androidx.compose.material.icons.outlined.PanTool
import androidx.compose.material.icons.outlined.PhoneAndroid
import androidx.compose.material.icons.outlined.PrivacyTip
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.Speed
import androidx.compose.material.icons.outlined.Terminal
import androidx.compose.material.icons.outlined.Slideshow
import androidx.compose.material.icons.outlined.UnfoldMore
import androidx.compose.ui.graphics.vector.ImageVector

/** The glyphs of the session screen and its panels, named for the SF Symbol each one stands in for. */
object SessionIcons {
    val apps: ImageVector get() = Icons.Outlined.FilterNone
    val holding: ImageVector get() = Icons.Filled.BackHand

    /** The pointer: an arrow whose tip is the top left corner of its box. */
    val pointerArrow: ImageVector by lazy {
        ImageVector.Builder("PointerArrow", 24.dp, 24.dp, 1f, 1f).path(fill = SolidColor(Color.White)) {
            moveTo(0f, 0f)
            lineTo(0f, 0.707f)
            lineTo(0.201f, 0.512f)
            lineTo(0.390f, 0.963f)
            lineTo(0.549f, 0.896f)
            lineTo(0.360f, 0.445f)
            lineTo(0.622f, 0.445f)
            close()
        }.build()
    }

    val keyboard: ImageVector get() = AppIcons.keyboard
    val keyboardOn: ImageVector get() = Icons.Filled.Keyboard
    val hideKeyboard: ImageVector get() = Icons.Outlined.KeyboardHide
    val clipboard: ImageVector get() = Icons.Outlined.ContentPaste
    val tab: ImageVector get() = Icons.AutoMirrored.Outlined.KeyboardTab
    val enter: ImageVector get() = Icons.AutoMirrored.Outlined.KeyboardReturn
    val delete: ImageVector get() = Icons.AutoMirrored.Outlined.Backspace
    val escape: ImageVector get() = Icons.Outlined.HighlightOff
    val settings: ImageVector get() = Icons.Outlined.Settings
    val up: ImageVector get() = Icons.Outlined.KeyboardArrowUp
    val down: ImageVector get() = Icons.Outlined.KeyboardArrowDown
    val left: ImageVector get() = Icons.AutoMirrored.Outlined.KeyboardArrowLeft
    val right: ImageVector get() = Icons.Outlined.KeyboardArrowRight
    val arrows: ImageVector get() = Icons.Outlined.OpenWith
    val collapse: ImageVector get() = Icons.Outlined.ExpandLess
    val immersive: ImageVector get() = Icons.Outlined.Fullscreen
    val exitImmersive: ImageVector get() = Icons.Outlined.FullscreenExit
    val fill: ImageVector get() = Icons.Outlined.AspectRatio
    val dim: ImageVector get() = Icons.Outlined.BrightnessLow
    val bright: ImageVector get() = Icons.Outlined.LightMode
    val sleep: ImageVector get() = Icons.Outlined.Bedtime
    val lockedShield: ImageVector get() = Icons.Filled.Shield
    val search: ImageVector get() = Icons.Outlined.Search
    val missionControl: ImageVector get() = Icons.Outlined.Dashboard
    val clearSearch: ImageVector get() = Icons.Outlined.Cancel
    val unfold: ImageVector get() = Icons.Outlined.UnfoldMore
    val phone: ImageVector get() = Icons.Outlined.PhoneAndroid
    val history: ImageVector get() = Icons.Outlined.History
    val add: ImageVector get() = Icons.Outlined.Add
    val hand: ImageVector get() = Icons.Outlined.PanTool
    val speed: ImageVector get() = Icons.Outlined.Speed
    val sound: ImageVector get() = Icons.Outlined.VolumeUp
    val key: ImageVector get() = Icons.Outlined.Key
    val mail: ImageVector get() = Icons.Outlined.Mail
    val privacy: ImageVector get() = Icons.Outlined.PrivacyTip
    val ticket: ImageVector get() = Icons.Outlined.ConfirmationNumber
    val gift: ImageVector get() = Icons.Outlined.CardGiftcard
    val share: ImageVector get() = Icons.Outlined.Share
    val microphone: ImageVector get() = Icons.Outlined.Mic
    val microphoneOff: ImageVector get() = Icons.Outlined.MicOff

    /** What F1 to F12 print on a Mac's top row; null where the key has no action the phone can post (dictation, Do Not Disturb). */
    val topRow: List<ImageVector?> get() = listOf(
        Icons.Outlined.BrightnessLow, Icons.Outlined.LightMode, Icons.Outlined.Dashboard, Icons.Outlined.Search, null, null,
        Icons.Outlined.SkipPrevious, Icons.Outlined.PlayArrow, Icons.Outlined.SkipNext,
        Icons.Outlined.VolumeOff, Icons.Outlined.VolumeDown, Icons.Outlined.VolumeUp,
    )

    val terminal: ImageVector get() = Icons.Outlined.Terminal
    val introduction: ImageVector get() = Icons.Outlined.Slideshow
}
