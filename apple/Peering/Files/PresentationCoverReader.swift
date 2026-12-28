import SwiftUI
import UIKit

/// Says whether something presented lies over the view this is placed in: a sheet, an alert, a full screen cover. SwiftUI tells a view under one nothing. UIKit dims the tint of everything under a presentation and takes what a full screen cover hides out of its window, and those two are what this reads.
struct PresentationCoverReader: UIViewRepresentable {
    let onChange: (Bool) -> Void

    func makeUIView(context: Context) -> PresentationCoverProbe {
        let probe = PresentationCoverProbe()
        probe.isUserInteractionEnabled = false
        probe.onChange = onChange
        return probe
    }

    func updateUIView(_ probe: PresentationCoverProbe, context: Context) {
        probe.onChange = onChange
    }
}

final class PresentationCoverProbe: UIView {
    var onChange: (Bool) -> Void = { _ in }
    private var isCovered = false

    override func tintColorDidChange() {
        super.tintColorDidChange()
        report()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        report()
    }

    private func report() {
        let covered = window == nil || tintAdjustmentMode == .dimmed
        guard covered != isCovered else { return }
        isCovered = covered
        onChange(covered)
    }
}
