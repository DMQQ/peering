import PeeringKit
import SwiftUI

extension SessionSurface {
    /// The rails are away exactly while the stick is up, so the two come and go in one motion.
    var railsAreAside: Bool { dragStick != nil && showsStick && isSideways }
}

extension SessionSurface {
    /// Upright the wheel is out only while it has a use: beside the stick, or with a panel open.
    var showsPortraitWheel: Bool { tourSpot == .screenScroll || (showsStick && (dragStick != nil || openPanel != nil)) }

    /// Above the dock, and above the panel when the stick is up over one.
    var portraitWheelInset: CGFloat {
        if dragStick != nil || tourSpot == .screenScroll, let panelTop = coveringPanelTop { return canvasSize.height - panelTop + ChromeMetrics.panelGap }
        return dockHeight + ChromeMetrics.edgeInset + ChromeMetrics.panelGap
    }
}

extension View {
    /// Drawn off the screen's edge. A visual effect on purpose: the frames the rails report stay put, so the picture does not re-centre under the drag.
    func slidAside(_ edge: HorizontalEdge, when isAside: Bool) -> some View {
        visualEffect { content, proxy in
            let travel = proxy.size.width + 120
            return content
                .offset(x: isAside ? (edge == .leading ? -travel : travel) : 0)
                .opacity(isAside ? 0 : 1)
        }
    }
}
