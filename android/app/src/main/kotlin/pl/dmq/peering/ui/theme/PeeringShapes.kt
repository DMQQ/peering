package pl.dmq.peering.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Shapes
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.dp

/**
 * The only place a corner radius is chosen. Every Material component reads these through MaterialTheme.shapes:
 * extraSmall for small tiles and menu items, small for chips and fields, medium for rows, large for cards and
 * menus, extraLarge for sheets, dialogs and floating bars. Buttons, chips and indicators use [PillShape].
 */
val peeringShapes = Shapes(
    extraSmall = RoundedCornerShape(12.dp),
    small = RoundedCornerShape(16.dp),
    medium = RoundedCornerShape(20.dp),
    large = RoundedCornerShape(28.dp),
    extraLarge = RoundedCornerShape(36.dp),
)

/** Fully rounded ends whatever the height. */
val PillShape: Shape = RoundedCornerShape(percent = 50)

/** Corners of the terminal keys, the iPhone's 7 for a single key and 9 for the wider ellipsis and the joined arrows. */
val KeyShape = RoundedCornerShape(7.dp)
val KeyGroupShape = RoundedCornerShape(9.dp)

/** The session chrome's radii, as the phone draws them. */
val PanelShape = RoundedCornerShape(22.dp)
val KeyboardBarShape = RoundedCornerShape(20.dp)
val DockCollapsedShape = RoundedCornerShape(35.dp)
val RailShape = RoundedCornerShape(18.dp)
val TrayShape = RoundedCornerShape(topStart = 22.dp, topEnd = 22.dp, bottomEnd = 35.dp, bottomStart = 35.dp)
val DockExpandedShape = RoundedCornerShape(28.dp)
val ChipKeyShape = RoundedCornerShape(9.dp)
val CompactKeyShape = RoundedCornerShape(10.dp)

/** The 28 point icon tile of a file row, radius 8 as the iPhone draws it. */
val FileTileShape = RoundedCornerShape(8.dp)

/** The strip of open shells: the track and the selected tab on it. */
val TrackShape = RoundedCornerShape(11.dp)

/** The terminal dock with a panel pulled out of it: its bottom stays as round as the shut dock. */
val DockPanelShape = RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp, bottomStart = 35.dp, bottomEnd = 35.dp)

/** The status card and the controls in it. */
val StatusCardShape = RoundedCornerShape(26.dp)
val ControlTileShape = RoundedCornerShape(14.dp)

/** A session card of the hub. */
val HubTileShape = RoundedCornerShape(22.dp)
val SearchCardShape = RoundedCornerShape(24.dp)

/** The stick mouse: a domed top and a flatter foot, as the phone draws it. */
val StickMouseShape = RoundedCornerShape(topStart = 48.dp, topEnd = 48.dp, bottomStart = 18.dp, bottomEnd = 18.dp)

/** The card over a paused picture. */
val NoticeCardShape = RoundedCornerShape(32.dp)
/** The paywall's plan cards, and its photograph where it is a card on a tour page. */
val PlanCardShape = RoundedCornerShape(18.dp)
val PhotoCardShape = RoundedCornerShape(bottomStart = 36.dp, bottomEnd = 36.dp)

/** A computer's card on the Connect screen. */
val MacCardShape = RoundedCornerShape(26.dp)

/** The connecting stage's failure card. */
val StageCardShape = RoundedCornerShape(22.dp)

/** The "Stream paused" card. */
val PausedCardShape = RoundedCornerShape(32.dp)

/** A step's box on the Add a Mac page. */
val StepBoxShape = RoundedCornerShape(24.dp)


/** The transfer toast over every screen. */
val ToastShape = RoundedCornerShape(24.dp)
