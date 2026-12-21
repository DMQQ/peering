import Foundation
import SwiftUI

extension SessionSurface {
    /// What a zoomed or mis-sized picture needs to be read from an exported log: the numbers the placement is computed from.
    func logPictureState(_ reason: String) {
        let pixels = model.capturePixelSize.map { "\(Int($0.width))x\(Int($0.height))" } ?? "none"
        model.activeSession?.logEvent(
            "picture \(reason): canvas \(Int(canvasSize.width))x\(Int(canvasSize.height)), source \(pixels), "
                + "zoom \(String(format: "%.2f", zoom)), base \(String(format: "%.2f", pictureBaseScale)), "
                + "pan \(Int(pan.width)),\(Int(pan.height))"
        )
    }

    /// Only a clip that is not the window is worth a line: that is the picture drawn into a box smaller than the screen.
    func logPictureLayout(clip: CGRect, window: CGRect?) {
        guard let window, clip.size != window.size else { return }
        let size = "\(Int(clip.width))x\(Int(clip.height)) at \(Int(clip.minX)),\(Int(clip.minY))"
        model.activeSession?.logEvent("picture clip \(size) is not the window \(Int(window.width))x\(Int(window.height))")
    }
}
