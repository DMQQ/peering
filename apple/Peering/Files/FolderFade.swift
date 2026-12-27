import SwiftUI

/// How a list's rows arrive when a browser changes folder in place: opacity alone, nothing moves.
/// Not a transition: a leaving list is a second scroll view alive under the new one, and quick taps stack them. The one list stays, and its rows are cut and eased back.
struct FolderFade: ViewModifier {
    let folder: String?
    /// Nothing to draw yet for the folder on screen. The rows ease in again once there is.
    let awaitsListing: Bool

    static let animation = Animation.easeOut(duration: 0.15)

    @State private var opacity: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .onChange(of: folder) { fadeIn() }
            .onChange(of: awaitsListing) { _, isAwaiting in
                if !isAwaiting { fadeIn() }
            }
    }

    private func fadeIn() {
        guard !reduceMotion else { return }
        var cut = Transaction()
        cut.disablesAnimations = true
        withTransaction(cut) { opacity = 0 }
        // The next turn of the run loop, so the cut above is drawn before the ease back.
        DispatchQueue.main.async {
            withAnimation(Self.animation) { opacity = 1 }
        }
    }
}

extension View {
    func folderFade(of folder: String?, awaitsListing: Bool) -> some View {
        modifier(FolderFade(folder: folder, awaitsListing: awaitsListing))
    }
}
