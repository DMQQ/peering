import SwiftUI

/// Dials a Mac by its address and port, for a network where it cannot be found by name.
struct ManualConnectionSheet: View {
    @Environment(SessionModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @FocusState private var addressFocused: Bool

    private var canConnect: Bool {
        !model.isBusy && !model.manualAddress.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            header
                .padding(.bottom, 24)
            HStack(spacing: 10) {
                field("Mac address", text: $model.manualAddress, keyboard: .URL)
                    .focused($addressFocused)
                field("Port", text: $model.manualPort, keyboard: .numberPad)
                    .frame(width: 92)
            }
            Spacer(minLength: 20)
            Button(action: connect) {
                Label("Connect", systemImage: "arrow.right")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .modifier(ProminentCapsule())
            .disabled(!canConnect)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 12)
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        .presentationDetents([.height(400)])
        .presentationDragIndicator(.hidden)
        .preferredColorScheme(.dark)
        .onAppear { addressFocused = model.manualAddress.isEmpty }
    }

    private var header: some View {
        VStack(spacing: 14) {
            Image(systemName: "network")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 60, height: 60)
                .background(.quaternary, in: Circle())
            Text(String(localized: "Connect by Address"))
                .font(.title3.weight(.semibold))
            Text(String(localized: "For a network where your Mac does not show up under Nearby. The address is in Peering on the Mac."))
                .font(.footnote)
                .foregroundStyle(ColorPalette.onGlassSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }

    private func field(_ title: LocalizedStringKey, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        TextField(title, text: text, prompt: Text(title).foregroundStyle(ColorPalette.onGlassTertiary))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(keyboard)
            .font(.system(size: 15, design: .monospaced))
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func connect() {
        model.connectToManualAddress()
        dismiss()
    }
}

#if DEBUG
#Preview("Empty address") {
    ManualConnectionSheet()
        .previewEnvironment(.noMacs)
}
#endif
