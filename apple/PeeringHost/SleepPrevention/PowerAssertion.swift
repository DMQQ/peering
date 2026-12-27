import Foundation
import IOKit.pwr_mgt

/// One IOKit power assertion, held or not. It belongs to the process, so it can never outlive the app.
struct PowerAssertion {
    private let type: String
    private let reason: String
    private var id: IOPMAssertionID = 0

    init(type: String, reason: String) {
        self.type = type
        self.reason = reason
    }

    /// Nil when it was already held, otherwise what IOKit answered.
    mutating func acquire() -> IOReturn? {
        guard id == 0 else { return nil }
        return IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason as CFString, &id)
    }

    mutating func release() {
        guard id != 0 else { return }
        IOPMAssertionRelease(id)
        id = 0
    }
}
