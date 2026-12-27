import PeeringKit
import SwiftUI

/// The height the words of a connecting or reconnecting screen take above and below the Mac, as laid out, so the Mac is sized by the room really left at any text size.
struct StageRoom: Equatable {
    var top: CGFloat = 0
    var bottom: CGFloat = 0

    var topReserve: CGFloat { StageMacFit.reserve(measured: top, fixed: ConnectingStage<EmptyView>.textTop) }
    var bottomReserve: CGFloat { StageMacFit.reserve(measured: bottom, fixed: ConnectingStage<EmptyView>.textBottom) }
}
