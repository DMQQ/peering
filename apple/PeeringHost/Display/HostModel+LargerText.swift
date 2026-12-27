import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore

extension HostModel {
    /// How far the phone's slider can go on the streamed display.
    func screenScaleSteps() -> Int {
        guard let id = largerText.displayToScale(for: capturingSource) else { return 0 }
        return virtualDisplays.display(for: id) == nil ? largerText.stepCount(of: id) : VirtualDisplayTextSizes.stepCount
    }

    /// A display this host made is drawn larger by its own smaller modes; a physical one by the system's.
    func updateLargerText() {
        let display = connectedClients.isEmpty ? nil : largerText.displayToScale(for: capturingSource)
        let made = display.flatMap { virtualDisplays.display(for: $0) }
        var changed = largerText.update(display: made == nil ? display : nil)
        // On where a display is held enlarged, which is also what a refused restore leaves behind with nobody connected.
        if largerText.heldDisplay != nil { sessionEffects.turnOn([.largerText]) }
        if virtualDisplays.setTextStep(largerText.level, on: made) { changed = true }
        guard changed, let source = capturingSource else { return }
        if let display { StreamedWindowFit.fit(source, onto: display) }
        // A mode switch is invisible to the display-added/removed notification, so the stream re-reads its size here.
        applyCaptureSource(source)
    }
}
