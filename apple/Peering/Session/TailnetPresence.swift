import Foundation
import RemoteCore

/// Whether this phone has a tailnet, remembered briefly: the Mac list asks on every draw, and listing the interfaces there froze it.
@MainActor
enum TailnetPresence {
    private static var last: (isUp: Bool, at: ContinuousClock.Instant)?

    static var isUp: Bool {
        if let last, .now - last.at < .seconds(3) { return last.isUp }
        let isUp = HostCandidates.thisDeviceOnTailnet()
        last = (isUp, .now)
        return isUp
    }
}
