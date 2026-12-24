import RemoteCore
import SwiftUI

/// Pairing another Mac, from the Connect tab's toolbar.
struct AddMacSheet: View {
    @Environment(SessionModel.self) private var model

    var body: some View {
        NavigationStack {
            FirstConnectionScreen { model.isAddingMac = false }
                .navigationTitle("Add a Mac")
                .navigationBarTitleDisplayMode(.inline)
                .sheetToolbar(onCancel: cancel)
        }
        // Swiping it away mid-pairing would leave the Mac waiting for a code.
        .interactiveDismissDisabled(isPairing)
        .preferredColorScheme(.dark)
    }

    private var isPairing: Bool {
        switch model.phase {
        case .connecting, .handshaking, .confirming: true
        default: false
        }
    }

    private func cancel() {
        if case .confirming = model.phase {
            model.confirmPairing(accepted: false)
        } else if isPairing {
            model.disconnect()
        }
        model.isAddingMac = false
    }
}
