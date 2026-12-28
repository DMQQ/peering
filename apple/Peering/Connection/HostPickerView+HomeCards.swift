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

                Button(action: searchAgain) {
                    Group {
                        if isSearching {
                            ProgressView().scaleEffect(0.6).tint(.secondary)
                                // The spinner grows with the text size and the circle does not.
                                .dynamicTypeSize(...DynamicTypeSize.large)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 28, height: 28)
                    .background(ColorPalette.surface, in: Circle())
                    .fingerTarget()
                    .accessibilityHidden(true)
                }
                .buttonStyle(RailButtonStyle())
                .disabled(isSearching)
                .accessibilityLabel("Search again")
                .accessibilityValue(isSearching ? Text("Looking for Macs on this network…") : Text(verbatim: ""))
            }

            ForEach(macs) { mac in
                // A paired Mac's card takes no transition: nothing but `hostArrival` can make a whole row transparent, and a paired Mac was once an empty gap above the count.
                if mac.isPaired {
                    pairedRow(mac.hostID)
                        .transition(.identity)
                } else if let host = model.hosts.first(where: { $0.id == mac.hostID }) {
                    nearbyRow(host)
                        .transition(Self.hostArrival)
                }
            }

            if model.localNetworkDenied { LocalNetworkNotice() }

            // The line is drawn in both states rather than inside each: as branches it was a different view either side of the first Mac arriving, and the sentences cross-faded.
            if macs.isEmpty {
                nearbyEmptyState
            } else {
                Text(foundLine(for: macs))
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

    /// The count is taken off the cards drawn above it; the browser's own sentence stands in only where it says something else.
    private func foundLine(for macs: [MacList.Entry]) -> String {
        let found = MacList.foundNearby(model.hosts.map(\.id), among: macs)
        guard found > 0, !model.browseFailed, !model.localNetworkDenied else { return model.browseStatus }
        return found == 1 ? String(localized: "1 Mac found") : String(localized: "\(found) Macs found")
    }

    private var nearbyEmptyState: some View {
        HStack(spacing: 12) {
            Image(systemName: "laptopcomputer")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.tertiary)
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                .accessibilityHidden(true)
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
                // First, because the Mac app is a download and someone who skipped the guide has no other way to find it.
                Text("Start with Peering on your Mac: install it from getpeering.app/download and open it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Link(destination: PeeringSite.download) {
                    Label("Get Peering for Mac", systemImage: "arrow.down.circle")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(ColorPalette.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(ColorPalette.accent.opacity(0.18), in: Capsule())
                        .fingerTarget()
                }
                .buttonStyle(RailButtonStyle(scale: 0.96))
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
            .accessibilityLabel("Protect paired Macs")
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
