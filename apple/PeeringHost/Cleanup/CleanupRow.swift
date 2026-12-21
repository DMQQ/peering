import SwiftUI

/// The last row of Settings: one button that undoes everything the app did to this Mac.
struct CleanupRow: View {
    @Environment(HostModel.self) private var model
    @State private var confirming = false
    @State private var working = false
    @State private var failure: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "trash")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(HostPalette.muted)
                .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text("Clean up Peering")
                    .font(.subheadline.weight(.medium))
                Text("Lets this Mac sleep normally again, resets Peering's permissions, erases its settings and pairings, and moves the app to the Trash.")
                    .hostCaption()
            }

            Spacer(minLength: 12)

            Button("Clean up…") { confirming = true }
                .disabled(working)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .confirmationDialog("Remove Peering from this Mac?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Clean up and quit", role: .destructive) { run() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your iPhones will have to pair again. You may be asked for your password to undo the sleep settings.")
        }
        .alert("Could not finish cleaning up", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") {}
        } message: {
            Text(failure ?? "")
        }
    }

    private func run() {
        working = true
        Task {
            defer { working = false }
            switch await model.cleanUpAndRemove() {
            case .cancelled: break
            case .failed(let message): failure = message
            case .finished(let warnings): if !warnings.isEmpty { failure = warnings.joined(separator: "\n") }
            }
        }
    }
}
