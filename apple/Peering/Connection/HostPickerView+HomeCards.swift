import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

extension HomeTab {
    // MARK: Cards

    var connectionsSection: some View {
        VStack(spacing: 0) {
            // Anchored after the padding so the highlight rings the block the eye sees, not the text inside.
            nearbyCardContent
                .padding(16)
                .tourAnchor(.connectNearby)
            Divider()
                .overlay(Color.white.opacity(0.1))
            pairedCardContent
                .padding(16)
                .tourAnchor(.connectTrusted)
            Divider()
                .overlay(Color.white.opacity(0.1))
            remotePairingEntry
                .tourAnchor(.connectRemote)
        }
        .cardBackground()
    }

    var nearbyCardContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                sectionLabel(String(localized: "Nearby"), systemImage: "dot.radiowaves.left.and.right")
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

            // The line is drawn in both states rather than inside each: as branches it was a different view either side of the first Mac arriving, and the sentences cross-faded.
            if !unpairedHosts.isEmpty {
                VStack(spacing: 8) {
                    ForEach(unpairedHosts) { host in
                        Button {
                            model.connect(to: model.relayIfLANIsOutOfReach(hostID: host.id) ?? .discovered(host))
                        } label: {
                            hostRow(host)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.isBusy || !isCompatible(host))
                        .transition(Self.hostArrival)
                    }
                }
            }

            if model.localNetworkDenied { LocalNetworkNotice() }

            if unpairedHosts.isEmpty {
                nearbyEmptyState
            } else if NearbyListing.showsSearchStatus(foundCount: model.hosts.count, listedCount: unpairedHosts.count) {
                Text(model.browseStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        // On the container, not each row: a transition cannot move a neighbour.
        .animation(reduceMotion ? nil : Motion.settle, value: model.hosts)
    }

    private var isSearching: Bool { isSearchingAgain || model.hosts.isEmpty }

    private var nearbyEmptyState: some View {
        HStack(spacing: 12) {
            Image(systemName: "laptopcomputer")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.tertiary)
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
            Text(model.hosts.isEmpty ? model.browseStatus : String(localized: "No other Macs on this network."))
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

    private var unpairedHosts: [DiscoveredHost] {
        let listed = Set(NearbyListing.listed(found: model.hosts.map(\.id), paired: Set(model.pairedHostIDs)))
        return model.hosts.filter { listed.contains($0.id) }
    }

    /// A fade and eight points of rise: `.move` would read as a list being rearranged rather than a name appearing.
    private static let hostArrival = AnyTransition.modifier(
        active: HostArrival(progress: 0),
        identity: HostArrival(progress: 1)
    )

    /// Rarely needed once a Mac is paired, so a quiet line under the list rather than a card of its own.
    var remotePairingEntry: some View {
        Button {
            showsRemotePairing = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "globe")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ColorPalette.accent)
                Text("Pair with a Mac elsewhere")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ColorPalette.ink)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .opacity(model.isBusy ? 0.5 : 1)
        .accessibilityHint(Text("Type or scan the device ID shown on it."))
    }

    var pairedCardContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionLabel(String(localized: "Trusted Macs"), systemImage: "checkmark.shield")

            if model.pairedHostIDs.isEmpty {
                HStack(spacing: 12) {
                    IconTile(symbol: "shield")
                    Text("A Mac appears here after your first secure pairing.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
            } else {
                VStack(spacing: 8) {
                    ForEach(model.pairedHostIDs, id: \.self) { hostID in
                        pairedRow(hostID)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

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

                Text("On the same network, choose your Mac from Nearby. If it is somewhere else, pair with the device ID from Devices in Peering on the Mac. Someone has to be at the Mac either way: it shows six digits and you enter them here.")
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
