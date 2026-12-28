import PeeringKit
import SwiftUI

/// Up only while the store of paired phones cannot be read. A Keychain that would not answer erases nothing and the card leaves by itself; damaged bytes never read again, so only that case offers the reset.
struct PairedDevicesUnreadableCard: View {
    let card: PairedDevicesWatch.Card
    let reset: () -> Void
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Your paired devices could not be read", systemImage: "lock.fill")
                .font(.title3.weight(.semibold))

            Text(explanation)
                .font(.callout)
                .foregroundStyle(HostPalette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: Self.readableWidth, alignment: .leading)

            if card.offersReset {
                Button("Reset paired devices", role: .destructive) { confirming = true }
                    .buttonStyle(.hostPrimary)
            }
        }
        .priorityPanel()
        .confirmationDialog("Reset paired devices?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Reset", role: .destructive, action: reset)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The pairings saved on this Mac are damaged and cannot be recovered. Resetting deletes them, and every iPhone will need to pair again.")
        }
    }

    /// The panel runs the width of the window, and a sentence that long is not read.
    private static let readableWidth: CGFloat = 560

    private var explanation: String {
        switch card {
        case .corrupt:
            String(localized: "The pairings saved on this Mac are damaged and cannot be read, so it turns every iPhone away. Reset them to pair your iPhones again.")
        case .keychainUnavailable:
            String(localized: "This Mac's Keychain was not available, so it turns every iPhone away. Nothing has been removed. Peering keeps trying, and this goes away once the Keychain can be read.")
        }
    }
}

#Preview("Damaged pairings") {
    PairedDevicesUnreadableCard(card: .corrupt, reset: {})
        .padding(HostStatusView.paneInset)
        .frame(width: 720)
        .background(HostPalette.backdrop)
        .preferredColorScheme(.dark)
}

#Preview("Keychain not available") {
    PairedDevicesUnreadableCard(card: .keychainUnavailable, reset: {})
        .padding(HostStatusView.paneInset)
        .frame(width: 720)
        .background(HostPalette.backdrop)
        .preferredColorScheme(.dark)
}
