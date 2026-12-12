import SwiftUI

extension SessionSurface {
    /// Erased for the same stack-depth reason as the pill's rows.
    var panelInfoTiles: AnyView { AnyView(PanelInfoTiles()) }

    /// Opt-in figures from Settings. Erased for the same reason as the pill's rows: one more view in this chain has overflowed the stack before.
    var statsReadout: AnyView { AnyView(PillStatsReadout(showsPing: showsPingInPill, showsVideo: showsVideoStatsInPill)) }
}
