import Foundation
import PeeringKit

extension SessionModel {
    /// Which object now stands for a Mac, what it replaced and what was let go: a redial builds a new object, and a picture frozen on an old one is only found by knowing which object was on screen.
    func logPlaced(_ session: MacSession, replacing old: MacSession?, retired: [MacSession]) {
        let gone = retired.map(\.logTag).joined(separator: ", ")
        session.logDiagnostic("""
            placed for mac \(session.macTag), \(session.lifecycle.state.logText), replacing \(old?.logTag ?? "nothing"), \
            retired \(gone.isEmpty ? "nothing" : gone), on screen \(activeSession?.logTag ?? "nothing"), \(sessions.count) held
            """)
    }
}
