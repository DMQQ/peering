import UIKit

/// The light tick a click on the Mac gives the hand. Played at the call, not through `sensoryFeedback`, which some clicks would need a counter only to drive.
enum ClickHaptic {
    private static let generator = UIImpactFeedbackGenerator(style: .light)

    static func play() {
        generator.impactOccurred()
    }
}
