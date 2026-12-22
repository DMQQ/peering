import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore

extension HostModel {
    /// How far the phone's slider can go on the streamed display.
    func screenScaleSteps() -> Int {
        guard let id = scaledDisplay() else { return 0 }
        return virtualDisplayInstance(for: id) == nil ? largerText.stepCount(of: id) : VirtualDisplayTextSizes.stepCount
    }

    /// A display this host made is drawn larger by its own smaller modes; a physical one by the system's.
    func updateLargerText() {
        let display = connectedClients.isEmpty ? nil : scaledDisplay()
        let made = display.flatMap { virtualDisplayInstance(for: $0) }
        var changed = largerText.update(display: made == nil ? display : nil)
        for other in managedVirtualDisplays where other.setTextStep(other === made ? largerText.level : 0) {
            changed = true
        }
        guard changed, let source = capturingSource else { return }
        if let display { fitStreamedWindows(onto: display, source: source) }
        // A mode switch is invisible to the display-added/removed notification, so the stream re-reads its size here.
        applyCaptureSource(source)
    }

    /// The display whose mode the phone's size choice changes: the streamed one, or for a window or an app the display that window is on, since its pixels follow that display's mode.
    private func scaledDisplay() -> CGDirectDisplayID? {
        // The display already enlarged keeps the job whatever is streamed: scaling moves windows and the capture can fall back to another display and back, and following each of those flipped two displays between modes every two seconds.
        if let held = largerText.heldDisplay { return held }
        guard let source = capturingSource else { return nil }
        let display: CGDirectDisplayID
        if let choice = scaledDisplayChoice, choice.source == source {
            display = choice.display
        } else {
            switch source {
            case .display(let id): display = id
            case .window(let id): display = Self.display(holding: id) ?? CGMainDisplayID()
            case .application: display = CGMainDisplayID()
            default: return nil
            }
            scaledDisplayChoice = (source, display)
        }
        return display
    }

    private static func display(holding windowID: UInt32) -> CGDirectDisplayID? {
        guard let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]])?.first,
              let boundsDictionary = info[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: boundsDictionary)
        else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        guard CGGetDisplaysWithRect(bounds, UInt32(ids.count), &ids, &count) == .success, count > 0 else { return nil }
        return ids[0]
    }
}
