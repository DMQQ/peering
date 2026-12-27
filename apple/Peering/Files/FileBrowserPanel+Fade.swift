import SwiftUI

extension FileBrowserPanel {
    /// How a folder's rows arrive: opacity alone, nothing moves.
    static let folderFade = Animation.easeOut(duration: 0.15)

    /// Nothing to draw yet for the folder on screen: no listing and no failure to report.
    var awaitsListing: Bool { directory == nil && failure == nil }

    func fadeListIn() {
        guard !reduceMotion else { return }
        var cut = Transaction()
        cut.disablesAnimations = true
        withTransaction(cut) { listOpacity = 0 }
        // The next turn of the run loop, so the cut above is drawn before the ease back.
        DispatchQueue.main.async {
            withAnimation(Self.folderFade) { listOpacity = 1 }
        }
    }
}
