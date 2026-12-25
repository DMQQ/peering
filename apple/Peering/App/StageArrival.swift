import SwiftUI

/// Where the connecting screen's Mac is on its way from the card that was tapped.
struct StageArrival: Equatable {
    /// The card's little screen, in global coordinates. Nil where no card was tapped.
    var source: CGRect?
    /// False while the Mac still sits in the card, on the way out and on the way back.
    var isLanded = true

    var isInCard: Bool { source != nil && !isLanded }
}

extension EnvironmentValues {
    @Entry var stageArrival = StageArrival()
}
