import PeeringKit
import RemoteCore
import SwiftUI

/// How long the Mac still holds this pairing open, counted down where the person is busy with the code.
struct PairingCountdown: View {
    let deadline: Date?

    /// When the Mac drops a pairing that starts waiting now.
    static func startingDeadline() -> Date { Date().addingTimeInterval(PairingGate.Limits().holdLimit) }

    /// Once the code is in, the Mac waits only so long for its own Approve click.
    static func deadlineAfterEntry(_ deadline: Date?) -> Date? {
        deadline.map { min($0, Date().addingTimeInterval(SessionSilenceLimits.approval)) }
    }

    var body: some View {
        if let deadline, deadline > .now {
            HStack(spacing: 6) {
                Image(systemName: "timer")
                Text("The code expires in \(Text(timerInterval: Date.now...deadline, countsDown: true))")
                    .monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
        }
    }
}
