import Foundation

/// Decides when the capture of one application has to be built again because the application's windows changed. An application's capture is made from the windows it has when it is chosen, so a window opened afterwards (Xcode's Organizer, a document, a dialog's own window) was never in the picture and could not be reached from the phone. Pure: the host reads the window list and hands it in.
public struct ApplicationWindowWatch: Sendable {
    /// A second look at the same new set before acting, so a window that flashes open and shut does not rebuild the stream.
    static let minimumGap: Duration = .seconds(3)

    private var processID: Int32?
    private var built: Set<UInt32> = []
    private var candidate: Set<UInt32>?
    private var lastRebuild: ContinuousClock.Instant?

    public init() {}

    /// True when the capture should be rebuilt now. The first look at an application only records what its capture was built from.
    public mutating func observe(processID: Int32, windows: Set<UInt32>, at now: ContinuousClock.Instant) -> Bool {
        guard self.processID == processID else {
            self.processID = processID
            built = windows
            candidate = nil
            return false
        }
        // An application with no windows left is handled by the capture's own recovery, which has the reason to say why.
        guard windows != built, !windows.isEmpty else {
            candidate = nil
            return false
        }
        guard candidate == windows else {
            candidate = windows
            return false
        }
        if let lastRebuild, now - lastRebuild < Self.minimumGap { return false }
        built = windows
        candidate = nil
        lastRebuild = now
        return true
    }

    /// The capture is of something other than an application.
    public mutating func reset() {
        processID = nil
        built = []
        candidate = nil
    }
}
