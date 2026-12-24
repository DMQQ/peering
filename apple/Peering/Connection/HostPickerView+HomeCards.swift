import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

extension HomeTab {
    // MARK: Cards

    var connectionsSection: some View {
        macListContent
            .tourAnchor(.connectMacs)
    }

    var macListContent: some View {
        let macs = listedMacs
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                sectionLabel(String(localized: "Your Macs"), systemImage: "laptopcomputer")
                Spacer()

                Button { showsManualConnection = true } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "network")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Connect by address")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(ColorPalette.surface, in: Capsule())
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(RailButtonStyle())

                Button(action: searchAgain) {
                    Group {
                        if isSearching {
                            ProgressView().scaleEffect(0.6).tint(.secondary)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 28, height: 28)
                    .background(ColorPalette.surface, in: Circle())
                }
                .buttonStyle(RailButtonStyle())
                .disabled(isSearching)
                .accessibilityLabel("Search again")
            }

            ForEach(macs) { mac in
                Group {
                    if mac.isPaired {
                        pairedRow(mac.hostID)
                    } else if let host = model.hosts.first(where: { $0.id == mac.hostID }) {
                        nearbyRow(host)
                    }
                }
                .transition(Self.hostArrival)
            }

            if model.localNetworkDenied { LocalNetworkNotice() }

            // The line is drawn in both states rather than inside each: as branches it was a different view either side of the first Mac arriving, and the sentences cross-faded.
            if macs.isEmpty {
                nearbyEmptyState
            } else {
                Text(model.browseStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        // On the container, not each row: a transition cannot move a neighbour.
        .animation(reduceMotion ? nil : Motion.settle, value: macs)
    }

    private var listedMacs: [MacList.Entry] {
        MacList.ordered(
            paired: model.pairedHostIDs,
            nearby: model.hosts.map(\.id),
            active: model.phase == .ready ? model.currentHostID : nil,
            reachable: Set(model.pairedHostIDs.filter { model.reachability(ofHost: $0).isReachable })
        )
    }

    private var isSearching: Bool { isSearchingAgain || model.hosts.isEmpty }

    private var nearbyEmptyState: some View {
        HStack(spacing: 12) {
            Image(systemName: "laptopcomputer")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.tertiary)
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
            Text(model.browseStatus)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A search that finds the same Macs changes nothing on screen, so the button spins for a moment to show it was heard.
    private func searchAgain() {
        model.restartBrowsing()
        isSearchingAgain = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            isSearchingAgain = false
        }
    }

    /// A fade and eight points of rise: `.move` would read as a list being rearranged rather than a name appearing.
    private static let hostArrival = AnyTransition.modifier(
        active: HostArrival(progress: 0),
        identity: HostArrival(progress: 1)
    )

    /// Rarely needed once a Mac is paired, so a quiet line under the list rather than a card of its own.
    var firstPairingCard: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: "wifi")

            VStack(alignment: .leading, spacing: 4) {
                Text("First connection")
                    .font(.subheadline.weight(.semibold))
                // First, because the Mac app is a download and someone who skipped the guide has no other way to find it. Bordered, not tinted: the one accent hue means "this is on". See ``ColorPalette``.
                Text("Start with Peering on your Mac: install it from getpeering.app/download and open it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Link(destination: PeeringSite.download) {
                    Label("Get Peering for Mac", systemImage: "arrow.down.circle")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.vertical, 4)

                Text("On the same network, choose your Mac under Your Macs. If it is somewhere else, pair with the device ID from Devices in Peering on the Mac. Someone has to be at the Mac either way: it shows six digits and you enter them here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .cardSurface()
    }

    var securityCard: some View {
        HStack(spacing: 12) {
            IconTile(symbol: "faceid")

            VStack(alignment: .leading, spacing: 3) {
                Text("Protect paired Macs")
                    .font(.subheadline.weight(.semibold))
                Text("Ask for \(DeviceAuthentication.biometryName), or your device passcode, when Peering is opened again.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Toggle("", isOn: Binding(
                get: { requiresBiometricUnlock },
                set: { requested in
                    guard requested else {
                        requiresBiometricUnlock = false
                        return
                    }
                    Task {
                        if await DeviceAuthentication.authenticate(
                            reason: String(localized: "Protect access to your paired Macs.")
                        ) {
                            requiresBiometricUnlock = true
                        }
                    }
                }
            ))
            .labelsHidden()
            .disabled(!DeviceAuthentication.isAvailable)
        }
        .cardSurface()
    }

    // MARK: Tips

    /// Tips wait for the screen to finish arriving: the frames a tour reads are those of the real views, and a ring measured off a card still in motion rings where the card used to be. An array because a screen with several tours (see ``SSHTerminalScreen``) orders them.
    var dueConnectTours: [Tour] {
        guard !hasSeenTourConnect, sectionsVisible else { return [] }
        return [.connect]
    }

}

// MARK: - Supporting types

private struct HostArrival: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .offset(y: (1 - progress) * 8)
    }
}
