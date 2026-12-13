import RemoteCore
import SwiftUI
import UIKit

struct RemotePairingSheet: View {
    @Environment(SessionModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var identifier = ""

    /// Kept together so the sentence disappears exactly when its text does. Clearing it from `onChange` races: a scan sets the field and submits in one turn, and the callback would wipe the scan's refusal.
    private struct Refusal: Equatable {
        let text: String
        let error: PairingPayloadError
    }

    @State private var refusal: Refusal?
    @State private var showsScanner = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.bottom, 24)
            TextField("Paste or type the device ID", text: $identifier, prompt: Text("Paste or type the device ID").foregroundStyle(ColorPalette.onGlassTertiary), axis: .vertical)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .submitLabel(.go)
                .font(.system(size: 15, design: .monospaced))
                .focused($fieldFocused)
                .onSubmit(submit)
                // Wrapped: a field that scrolls sideways hides the back half of a 36-character ID.
                .lineLimit(1...3)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack {
                fillButton(String(localized: "Paste"), systemImage: "doc.on.clipboard") {
                    if let text = UIPasteboard.general.string { identifier = text }
                }
                Spacer()
                fillButton(String(localized: "Scan code"), systemImage: "qrcode.viewfinder") {
                    fieldFocused = false
                    showsScanner = true
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 12)
            if let warning {
                Text(warning)
                    .font(.footnote)
                    .foregroundStyle(ColorPalette.onGlassSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.top, 14)
            }
            Spacer(minLength: 20)
            Button(action: submit) {
                Label("Pair", systemImage: "arrow.right")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .modifier(ProminentCapsule())
            .disabled(!canPair)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 12)
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        // The system's own sheet, as for unlocking a Mac: on iOS 26 a short detent floats as glass.
        .presentationDetents([.height(470)])
        .presentationDragIndicator(.hidden)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showsScanner) {
            NavigationStack {
                PairingCodeScanner { payload in
                    showsScanner = false
                    identifier = payload
                    submit()
                    return true
                }
                .ignoresSafeArea()
                .navigationTitle("Scan the Mac's code")
                .navigationBarTitleDisplayMode(.inline)
                .sheetToolbar(onCancel: { showsScanner = false })
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            Image(systemName: "globe")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 60, height: 60)
                .background(.quaternary, in: Circle())
            Text(String(localized: "Pair from Another Network"))
                .font(.title3.weight(.semibold))
            Text(footer)
                .font(.footnote)
                .foregroundStyle(ColorPalette.onGlassSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }

    /// A refusal outranks the relay notice: only one fits under the field.
    private var warning: String? {
        if let refusal, refusal.text == identifier { return PairingPayloadText.message(for: refusal.error) }
        if !model.allowsRelay {
            return String(localized: "Remote access is turned off in Settings. Turn it on to reach a Mac from another network.")
        }
        // Said rather than only greying the button: pairing opens a connection of its own, so the open one has to end first.
        if model.isBusy {
            return String(localized: "Disconnect from your current Mac first, then pair this one.")
        }
        return nil
    }

    private var canPair: Bool {
        !model.isBusy
            && model.allowsRelay
            && !identifier.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func fillButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(ColorPalette.accent)
        }
        .buttonStyle(.plain)
    }

    private var footer: String {
        String(localized: "The ID is on the Mac's Devices screen. Someone has to be at the Mac: it shows six digits to type here.")
    }

    private func submit() {
        fieldFocused = false
        if let failure = model.pairWithRemoteMac(hostID: identifier) {
            refusal = Refusal(text: identifier, error: failure)
        } else {
            dismiss()
        }
    }
}

#if DEBUG
#Preview("Empty device ID") {
    RemotePairingSheet()
        .previewEnvironment(.pairedMacsAway)
}
#endif
