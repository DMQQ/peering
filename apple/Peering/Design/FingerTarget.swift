import SwiftUI

/// What takes a touch, grown to 44 points on whichever side is shorter, without moving anything.
private nonisolated struct FingerTarget: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: -max(0, (44 - rect.width) / 2), dy: -max(0, (44 - rect.height) / 2)))
    }
}

extension View {
    /// For a control drawn smaller than a finger. Put it on the button's label.
    func fingerTarget() -> some View { contentShape(FingerTarget()) }
}
