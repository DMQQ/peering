import PeeringKit
import SwiftUI

extension View {
    /// Sets `note` once `isWaiting` (connected, first picture not drawn) has held for ``SessionCover/slowPictureAfter`` and clears it the moment the wait ends. The Mac has answered by then, so "still trying" would be untrue, and the step row alone read as stuck.
    func notesLongPictureWait(_ isWaiting: Bool, note: Binding<String?>) -> some View {
        task(id: isWaiting) {
            guard isWaiting else {
                note.wrappedValue = nil
                return
            }
            try? await Task.sleep(for: SessionCover.slowPictureAfter)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.tap) {
                note.wrappedValue = String(localized: "The Mac is still preparing its screen.")
            }
        }
    }
}
