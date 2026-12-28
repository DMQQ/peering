import SwiftUI

extension View {
    /// Goes on the label of a button drawn smaller than a finger: a 44 point hit area behind it that takes no room, so nothing around it moves.
    func minimumHitArea(alignment: Alignment = .center) -> some View {
        background(alignment: alignment) {
            Color.clear
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
    }
}
