import AppKit
import RemoteCore
import SwiftUI

struct FirstConnectionOnboardingView: View {
    @Environment(HostModel.self) private var model
    let onContinue: () -> Void


    var body: some View {
        ZStack {
            HostPalette.backdrop.ignoresSafeArea()
            HostPalette.stageLight.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 26) {
                    header

                    if model.pairing != nil || model.lastOutcome != nil {
                        livePairingCard
                    }

                    AddPhoneView()

                    FeatureStripView()

                    Button("Skip for now", action: onContinue)
                        .buttonStyle(.hostSecondary)
                }
                .frame(maxWidth: 680)
                .padding(.horizontal, 36)
                .padding(.vertical, 44)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(minWidth: 720, idealWidth: 900, minHeight: 560, idealHeight: 680)
        .task { model.start() }
        .onChange(of: model.connectedClients.isEmpty) { _, isEmpty in
            if !isEmpty { onContinue() }
        }
        .pairingApprovalSheet(model.pairing) { model.resolvePairing(approved: $0) }
    }

    private var header: some View {
        VStack(spacing: 16) {
            StepProgressView(step: 3)

            VStack(spacing: 8) {
                Text("Pair your first iPhone")
                    .font(HostDisplayFont.display(34))
                    .tracking(-1)
                    .multilineTextAlignment(.center)

                Label(model.status.isListening ? "Waiting for your iPhone" : "Starting…", systemImage: "dot.radiowaves.left.and.right")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(model.status.isListening ? HostPalette.success : HostPalette.muted)
            }
        }
    }

    @ViewBuilder
    private var livePairingCard: some View {
        if let pairing = model.pairing, !pairing.needsApproval {
            VStack(spacing: 14) {
                Text(pairing.isRemote
                     ? String(localized: "\(pairing.clientName) reached this Mac over the relay. Read the six digits out to whoever is holding it.")
                     : String(localized: "Scan this code with Peering, or enter the six digits on \(pairing.clientName)."))
                    .font(.callout)
                    .foregroundStyle(HostPalette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(formattedPairingCode(pairing.code))
                    .font(.system(size: 42, weight: .semibold, design: .monospaced))
                    .tracking(2)
                    .textSelection(.enabled)

                if let image = qrCodeImage(encoding: PairingPayload.encode(code: pairing.code, secret: pairing.secret)) {
                    Image(nsImage: image)
                        .interpolation(.high)
                        .resizable()
                        .frame(width: 180, height: 180)
                        .padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityLabel("Pairing QR code")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(20)
            .priorityPanel()
        } else if let outcome = model.lastOutcome {
            HStack(spacing: 12) {
                Image(systemName: outcome.accepted ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(outcome.accepted ? HostPalette.ink : HostPalette.muted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(outcome.accepted ? "Device paired" : "Pairing cancelled")
                        .font(.headline)
                    Text(outcome.accepted
                         ? String(localized: "\(outcome.clientName) can now reconnect automatically.")
                         : String(localized: "\(outcome.clientName) was not added to trusted devices."))
                        .font(.caption)
                        .foregroundStyle(HostPalette.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .hostPanel()
        }
    }
}

#Preview {
    FirstConnectionOnboardingView(onContinue: {})
        .environment(HostModel())
}
