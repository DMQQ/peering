import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

extension HomeTab {
    // MARK: Rows

    func pairedRow(_ hostID: String) -> some View {
        let reach = model.reachability(ofHost: hostID)
        let isActive = model.currentHostID == hostID && model.phase == .ready
        let wait = model.waitStatus(ofHost: hostID)
        return VStack(spacing: 8) {
            ZStack(alignment: .bottom) {
                ZStack(alignment: .topTrailing) {
                    macCardButton(hostID, reach: reach, isActive: isActive, wait: wait)
                        .accessibilitySortPriority(1)
                    connectionMenu(hostID, reach: reach)
                }
                macShortcuts(hostID)
            }
            // The Mac before the buttons laid over it.
            .accessibilityElement(children: .contain)
            if let wait {
                MacWaitNote(
                    status: wait,
                    relayIsOff: !model.allowsRelay,
                    platform: HostPlatformMemory().platform(forHostID: hostID),
                    stop: { model.stopWaitingForMac() },
                    lookAgain: { model.openMac(hostID: hostID) }
                )
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Motion.settle, value: wait)
    }

    private func macCardButton(
        _ hostID: String, reach: SessionModel.Reachability, isActive: Bool, wait: MacWait.Status?
    ) -> some View {
        Button {
            // The open Mac is gone back to without a connecting screen, so there is nothing to grow.
            model.connectingCover.origin = isActive ? nil : cardFrames[hostID]
            model.connectingCover.macOrigin = isActive ? nil : macFrames[hostID]
            model.openMac(hostID: hostID)
        } label: {
            // No chevron: tapping connects, an action rather than a place.
            MacCard(
                hostID: hostID,
                name: model.macName(hostID: hostID),
                detail: pairedRowDetail(hostID: hostID, reach: reach, isActive: isActive, wait: wait),
                status: isActive ? .connected : (reach.isReachable ? .online : .offline),
                frame: model.computerFrame(ofHost: hostID),
                isLookedFor: wait == .looking,
                footerHeight: MacCard.shortcutsHeight,
                onMacFrame: { macFrames[hostID] = $0 }
            )
        }
        .buttonStyle(RailButtonStyle(scale: 0.98))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrames[hostID] = $0 }
        // Not disabled for the open Mac, for the reason it is not gated: this is the way back to it.
        .disabled(model.isBusy && !isActive)
    }

    /// Straight to one tab of that Mac's hub, without passing through its screen first.
    /// Two of these four sentences are admissions, hence ``SessionModel/Reachability`` rather than a Bool: "Last used" says it has not found out whether the Mac is up, and even "Not reachable" is not "offline", since a Mac can be awake on its own network while registered nowhere.
    func pairedRowDetail(
        hostID: String,
        reach: SessionModel.Reachability,
        isActive: Bool,
        wait: MacWait.Status?
    ) -> String {
        switch wait {
        case .looking: return String(localized: "Looking for this Mac…")
        case .notFound: return String(localized: "Not found")
        case nil: break
        }
        let name = model.macName(hostID: hostID)
        let sharesItsName = model.pairedHostIDs.contains {
            $0 != hostID && model.macName(hostID: $0) == name
        }
        if sharesItsName { return String(hostID.prefix(8)) }

        if isActive {
            // "Tap to go back" is readable exactly when the picture is not on screen (see ``SessionModel/isSessionOnScreen``).
            let path = reach == .nearby ? String(localized: "Connected via LAN") : String(localized: "Connected via Relay")
            return model.isSessionOnScreen ? path : String(localized: "\(path) · tap to go back")
        }
        switch reach {
        case .nearby: return String(localized: "Nearby · tap to connect")
        case .viaRelay: return String(localized: "Online · tap to connect")
        case .notRegistered:
            guard let last = model.lastConnectedAt[hostID] else { return String(localized: "Not reachable") }
            return String(localized: "Not reachable · last used ")
                + RelativeDateTimeFormatter().localizedString(for: last, relativeTo: Date())
        case .unknown:
            if model.relayReachable == false {
                return String(localized: "Relay unavailable · connect over LAN")
            }
            if let last = model.lastConnectedAt[hostID] {
                return String(localized: "Last used ")
                    + RelativeDateTimeFormatter().localizedString(for: last, relativeTo: Date())
            }
            return model.allowsRelay ? String(localized: "Not nearby · will try relay") : String(localized: "Not nearby · LAN only")
        }
    }

    /// A Mac on this network that has never been paired. One this app cannot talk to is told what to do, not a version number (it stays in the diagnostics).
    func nearbyRow(_ host: DiscoveredHost) -> some View {
        Button { model.openMac(hostID: host.id) } label: {
            MacCard(
                hostID: host.id,
                name: model.displayName(forHostID: host.id) ?? host.name,
                detail: String(localized: "Nearby · tap to pair"),
                status: .online,
                tag: isCompatible(host) ? nil : String(localized: "UPDATE")
            )
        }
        .buttonStyle(RailButtonStyle(scale: 0.98))
        .disabled(model.isBusy || !isCompatible(host))
    }

    /// Shown only while the key cannot be loaded or made. No reset: a new identity is a new client ID and a fresh free allowance. The model builds the identity in `init`, so the next launch is a real retry.
    func identityFailureCard(_ failure: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("This device has no identity", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(ColorPalette.ink)
            Text(failure)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Nothing can be paired until this is fixed. Peering will try again the next time it starts.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .cardSurface()
    }

    /// A locked Keychain deletes nothing: the card clears itself once the pairings can be read. Damaged data cannot be read ever again, so that case offers the reset.
    var pinsUnreadableCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Your paired Macs could not be read", systemImage: "lock.fill")
                .foregroundStyle(ColorPalette.ink)
            if model.pinsNeedReset {
                Text("The pairings saved on this iPhone are damaged and cannot be read. Reset them to pair your Macs again. No new pairing is saved until then.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ResetPairedMacsButton(model: model)
                    .font(.caption.weight(.semibold))
            } else {
                Text("The iPhone's Keychain was not available. Unlock the iPhone and reopen Peering. Nothing has been removed, and no new pairing is saved until this is fixed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button("Dismiss") { model.pinsUnreadableNoticeShown = false }
                .font(.caption.weight(.semibold))
        }
        .cardSurface()
    }

    func sectionLabel(_ title: String, systemImage: String) -> some View {
        Controls.sectionLabel(title, systemImage: systemImage)
    }

    func isCompatible(_ host: DiscoveredHost) -> Bool {
        guard let version = host.protocolVersion else { return true }
        return version == ProtocolInfo.version
    }
}
