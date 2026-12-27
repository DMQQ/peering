import AppKit
import PeeringKit
import RemoteCore
import SwiftUI

extension HostMenuBarContent {
    func updateRow(_ version: String) -> some View {
        Button { updater.install() } label: {
            HStack(spacing: 9) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Update available")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.primary)
                    Text("Version \(version)")
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                }
                Spacer(minLength: 0)
                Text(updater.readyToInstall ? "Restart" : "Install")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.accentColor, in: Capsule())
            }
            .padding(12)
            .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: HostPalette.panelRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(!updater.canInstall)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    var setupCard: some View {
        card {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(HostPalette.caution)
                    .accessibilityHidden(true)
                Text("Peering needs Screen Recording and Accessibility before a phone can connect.")
                    .font(.system(size: 12))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Finish Setup") { openMainWindow() }
                .buttonStyle(.hostPrimary)
        }
    }

    var addPhoneButton: some View {
        Button { openMainWindow() } label: {
            Label("Add your iPhone", systemImage: "plus")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.hostPrimary)
    }

    var devicesCard: some View {
        card(title: String(localized: "Connected")) {
            VStack(spacing: 8) {
                    ForEach(model.connectedClients) { client in
                        HStack(spacing: 9) {
                            Image(systemName: "iphone")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color.primary)
                                .frame(width: 26, height: 26)
                                .background(Color.primary.opacity(0.08), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(client.name)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)
                                    pathBadge(for: client)
                                }
                                Text(usageEstimate)
                                    .font(.caption2)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                                    .contentTransition(.numericText())
                            }
                            Spacer(minLength: 0)
                            // The system's timer text counts on its own, without rebuilding the card every second.
                            Text(timerInterval: client.since...Date.distantFuture, countsDown: false)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    fileSendRow
            }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func pathBadge(for client: ConnectedClient) -> some View {
        let path = model.path(of: client)
        return Text(path.badge)
            .font(.system(size: 9, weight: .bold))
            .tracking(0.4)
            .foregroundStyle(Color.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(HostPalette.raised, in: Capsule())
            .help(Self.pathHelp(path))
    }

    private static func pathHelp(_ path: PathKind) -> String {
        switch path {
        case .lan: String(localized: "On this network")
        case .relay: String(localized: "Over the internet, through the relay")
        case .tailnet: String(localized: "Through your Tailscale network")
        case .ipv6, .forward, .punched: String(localized: "Over the internet, straight to the device")
        }
    }

    /// The host's own cost shared evenly across the attached devices, which is an estimate:
    /// capture and encoding are one pipeline, not one per device.
    private var usageEstimate: String {
        guard let rates = model.resources.rates else { return String(localized: "Measuring…") }
        let share = Double(max(1, model.connectedClients.count))
        let cpu = HostResourceSampler.percent(rates.cpuOfMachine / share)
        return String(localized: "≈ \(cpu) CPU · \(HostResourceSampler.networkText(rates.bytesPerSecond / share))")
    }

    var sleepCard: some View {
        let sleep = model.sleepPrevention
        return card(title: String(localized: "Sleep")) {
            switchRow(
                String(localized: "Keep Mac reachable"),
                symbol: "wifi",
                isOn: Binding(
                    get: { sleep.preventLidCloseSleep },
                    set: { sleep.setPreventLidCloseSleep($0) }
                ),
                note: sleep.keepAwakeWithheld ? String(localized: "Not being held: this Mac sleeps on its own") : nil
            )

            // Setting it up needs the explanation in the window, so the switch appears once that is done.
            if sleep.lidClose.ruleInstalled == true {
                let notInForce = sleep.lidClose.isOn && !sleep.keepAwakeWithheld
                    && sleep.lidClose.systemState == .off
                switchRow(
                    String(localized: "Run with the lid closed"),
                    symbol: "laptopcomputer",
                    isOn: Binding(
                        get: { sleep.lidClose.isOn },
                        set: { wanted in Task { await sleep.lidClose.set(wanted) } }
                    ),
                    note: notInForce ? String(localized: "Not in force: this Mac still sleeps on a closed lid") : nil
                )
                .disabled(sleep.lidClose.isBusy)
            }

            if sleep.asksToReleaseKeepAwake {
                Button {
                    Task { await sleep.releaseKeepAwakeNow() }
                } label: {
                    Text("Nobody is connected: let this Mac sleep")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.hostSecondary)
                .transition(.opacity)
            }
        }
        .animation(HostMotion.state, value: sleep.asksToReleaseKeepAwake)
    }
}
