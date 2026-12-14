import PeeringKit
import RemoteCore
import SwiftUI

/// Shown once a phone has typed the digits by hand: unlike a scanned QR code, that proves nothing to the Mac, so its user is the one who decides. A standard sheet over the window, because a decision that cannot be ignored should not sit among the panels where it can.
struct PairingApprovalSheet: View {
    let clientName: String
    let isRemote: Bool
    let resolve: (Bool) -> Void

    /// Taken when the sheet opens: the Mac ends the request after this long without hearing from the phone, so the countdown runs to the same moment unless the phone speaks in between.
    @State private var endsAt = Date.now.addingTimeInterval(SessionSilenceLimits.approval)

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "iphone.gen3")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.secondary)
            Text("Pair \(clientName)?")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            // Not "it entered the code": the digits can be computed by anyone on the connection, and the name is whatever the device chose to call itself.
            Text(isRemote
                 ? String(localized: "A device calling itself this asked to control this Mac through the relay. Approve only if you are pairing it right now.")
                 : String(localized: "A device calling itself this asked to control this Mac. Approve only if you are pairing it right now."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("Declined automatically in \(Text(timerInterval: .now...endsAt, countsDown: true))")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.tertiary)
            HStack(spacing: 10) {
                Button("Decline") { resolve(false) }
                    .keyboardShortcut(.cancelAction)
                Button("Approve") { resolve(true) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .padding(.top, 4)
        }
        .padding(24)
        .frame(width: 380)
    }
}

extension View {
    /// Presents the approval question while a pairing waits on the Mac user. Closing the sheet any other way counts as declining, so nothing is left waiting on a window that is gone.
    func pairingApprovalSheet(_ pairing: PairingPrompt?, resolve: @escaping (Bool) -> Void) -> some View {
        sheet(isPresented: Binding(
            get: { pairing?.needsApproval == true },
            set: { if !$0, pairing?.needsApproval == true { resolve(false) } }
        )) {
            if let pairing {
                PairingApprovalSheet(clientName: pairing.clientName, isRemote: pairing.isRemote, resolve: resolve)
            }
        }
    }
}
