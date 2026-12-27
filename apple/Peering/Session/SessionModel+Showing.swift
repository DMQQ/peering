import PeeringKit
import RemoteCore

/// What several places on screen can ask to be shown. Each is one call, so every way of asking behaves alike.
extension SessionModel {
    /// The app the phone has asked to see, whether or not its picture has arrived. ``shownApplicationBundleID`` waits for the picture.
    var requestedApplicationBundleID: String? {
        activeSourceID.flatMap { bundleIdentifier(ofSource: $0) }
    }

    /// Says whether there was a screen to show.
    @discardableResult
    func showMainDisplay() -> Bool {
        guard let display = catalog?.displays.first else {
            logSourceNotAsked("the main display", because: catalog == nil ? "no catalogue has arrived" : "the catalogue lists no display")
            return false
        }
        selectSource(display.source)
        return true
    }

    /// Through ``selectSource(_:)`` so the choice is recorded: a send alone leaves the next tap back looking like no move.
    func followDisplay(_ displayID: UInt32) {
        let source = CaptureSource.display(displayID)
        guard activeSourceID != source.stableID else { return logSourceNotAsked(source.stableID, because: "it is already the source asked for") }
        selectSource(source)
    }

    /// The Space goes out first, so the Mac rearranges the desktop while the picture is where it was; the other order shows the screen being left and then a second jump.
    func showDesktop(display: UInt32, index: Int) {
        send(.switchToSpace(display: display, index: index))
        followDisplay(display)
    }

    /// The arrangement is forgotten too, so it does not return.
    func closeMosaic() {
        guard let display = catalog?.displays.first ?? catalog?.all.first else { return }
        if let hostID = activeSession?.hostID { MosaicArrangementStore.save([], hostID: hostID) }
        selectSource(display)
    }

    /// Puts the question up and says so, when the tapped app has more than one window.
    func asksWhichWindow(of bundleIdentifier: String) -> Bool {
        guard catalog?.offersWindowChoice(application: bundleIdentifier) == true else { return false }
        WindowPickerRequests.shared.bundleIdentifier = bundleIdentifier
        return true
    }

    /// A second tap on the app already asked for gives the whole screen back: a single app's window is hard to get out of otherwise.
    func toggleApplication(_ bundleIdentifier: String) {
        if requestedApplicationBundleID == bundleIdentifier, showMainDisplay() { return }
        openApplication(bundleIdentifier)
    }
}
