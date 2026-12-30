import AppKit
import PeeringKit
import RemoteCore
import SwiftUI

extension HostStatusView {
    var devicesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionHeading(String(localized: "Devices"), detail: String(localized: "Phones trusted to reach this Mac."))
                Spacer()
                if !model.pairedClientIDs.isEmpty {
                    Button("Forget all", role: .destructive) { confirmsForgetAll = true }
                        .buttonStyle(.hostSecondary)
                }
            }

            if !model.pairedClientIDs.isEmpty {
                let offline = model.pairedClientIDs.filter { !model.isConnected($0) }
                deviceList(of: model.connectedClients.map(\.id) + offline)
            } else if model.pairedDevices.card == nil {
                // Only a list that was read is empty: one that could not be read says nothing of who is paired, and the card above says why.
                VStack(alignment: .leading, spacing: 12) {
                    Text("No iPhones paired yet").hostBody()
                    Button("Add your iPhone") {
                        withAnimation(HostMotion.state) { section = .overview }
                    }
                    .buttonStyle(.hostPrimary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hostPanel()
            }
        }
    }

    func deviceList(of ids: [String]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                if index > 0 { Divider().padding(.leading, 62) }
                deviceRow(id: id)
            }
        }
        .hostPanel()
    }

    /// A pin carries no name, so an unattached device is named from the last time it connected.
    private func deviceRow(id: String) -> some View {
        let client = model.connectedClients.first { $0.id == id }
        let name = client?.name ?? model.displayName(for: id)
        let isConnected = client != nil
        return HStack(spacing: 12) {
            Image(systemName: isConnected ? "iphone.radiowaves.left.and.right" : "iphone")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isConnected ? HostPalette.success : HostPalette.muted)
                .frame(width: 36, height: 36)
                .background(HostPalette.raised, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(client.map { String(localized: "Connected · \($0.elapsedDescription())") } ?? String(localized: "Trusted · not connected"))
                    .hostCaption(isConnected ? HostPalette.success : HostPalette.muted)
                    .monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            .help(String(localized: "Device ID \(id)"))
            Spacer(minLength: 12)
            if isConnected {
                Button("Disconnect") { model.disconnect(clientID: id) }
                    .buttonStyle(.hostSecondary)
                    .help(String(localized: "Disconnect \(name). It stays trusted and can reconnect"))
                    .accessibilityLabel(String(localized: "Disconnect \(name). It stays trusted and can reconnect"))
            }
            Button("Forget", role: .destructive) { forgetDevice = (id, name) }
                .buttonStyle(.hostSecondary)
                .help(String(localized: "Forget \(name). It will have to pair again"))
                .accessibilityLabel(String(localized: "Forget \(name). It will have to pair again"))
        }
        .padding(14)
    }
}
