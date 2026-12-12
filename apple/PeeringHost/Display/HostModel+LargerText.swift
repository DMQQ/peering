import CoreGraphics
import RemoteCore

extension HostModel {
    /// Only a physical display: one this host made is already sized for the phone.
    func updateLargerText() {
        var display: CGDirectDisplayID?
        if !connectedClients.isEmpty, case .display(let id)? = capturingSource, virtualDisplayInstance(for: id) == nil {
            display = id
        }
        guard largerText.update(display: display), let source = capturingSource else { return }
        // A mode switch is invisible to the display-added/removed notification, so the stream re-reads its size here.
        applyCaptureSource(source)
    }
}
