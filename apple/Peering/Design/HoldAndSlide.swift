import SwiftUI
import UIKit

/// A hold on a button, and the same finger sliding on from it into what the hold opened. UIKit's recogniser, which leaves a scroll view around it, as in the dock, its pan until the hold has begun.
struct HoldAndSlide: UIGestureRecognizerRepresentable {
    var began: () -> Void
    /// Where on the screen the finger is, each time it moves after the hold.
    var moved: (CGPoint) -> Void
    var lifted: () -> Void
    /// The system took the touch away.
    var cancelled: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.35
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began: began()
        case .changed: moved(context.converter.location(in: .global))
        case .ended: lifted()
        case .cancelled: cancelled()
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        // Beside the button's own gesture, which otherwise keeps the hold from ever beginning. Never beside a scroll view's pan: a finger sliding to the card would move the dock from under it.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            !(other.view is UIScrollView)
        }
    }
}
