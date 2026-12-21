import RemoteCore
import SwiftUI

extension SessionSurface {
    /// Only while a Mac that reports its display modes is connected: a virtual display is already sized for the phone and has none to step through.
    var canChangeScreenScale: Bool {
        model.canChangeMacHost && (model.macHostSettings?.screenScaleSteps ?? 0) > 0
    }

    var screenScaleRow: some View {
        ScreenScaleSlider(
            steps: model.macHostSettings?.screenScaleSteps ?? 0,
            current: model.macHostSettings?.screenScale ?? 0,
            // Held open while the thumb is down: the card closes itself after a moment, which would take the slider away mid-drag.
            onEditingChanged: { if $0 { statusBarCollapseTask?.cancel() } },
            commit: { model.changeMacHost(HostSettings(screenScale: $0)) }
        )
    }
}
