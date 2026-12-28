import PeeringKit
import RemoteCore
import SwiftUI

extension HomeTab {
    var showsUnacknowledgedFailure: Bool {
        guard let message = model.failureMessage else { return false }
        return message != acknowledgedFailure
    }

    var failurePresentation: FailurePresentation {
        let presentation = unadaptedFailurePresentation
        let platform = model.hostPlatform
        return FailurePresentation(
            title: platform.adapt(presentation.title),
            message: platform.adapt(presentation.message),
            isRelayFailure: presentation.isRelayFailure
        )
    }

    private var unadaptedFailurePresentation: FailurePresentation {
        let detail = model.failureMessage ?? String(localized: "The connection could not be completed.")
        if model.failureCause == .anotherDeviceConnected {
            return FailurePresentation(title: String(localized: "This Mac is in use"), message: detail, isRelayFailure: false)
        }
        // Where the picture was, not how it was dialled: a relayed session that had moved onto the LAN did not fail at the relay.
        guard model.sessionPath?.current == .relay else {
            return FailurePresentation(title: String(localized: "Could not connect"), message: detail, isRelayFailure: false)
        }

        switch model.failureCause?.card {
        case .hostNotRegistered:
            // A first pairing that found nothing: the relay answers the same whether the Mac is asleep or the ID was mistyped, and the ID is what the user can check.
            if let pairingID = model.remotePairingHostID {
                return FailurePresentation(
                    title: String(localized: "No Mac answered"),
                    message: String(localized: "No Mac answered to \(pairingID). Check that the whole ID was copied or scanned from the Mac, and that the Mac is awake with Peering open."),
                    isRelayFailure: false
                )
            }
            return FailurePresentation(
                title: String(localized: "Mac is not available"),
                message: String(localized: "The relay is working, but this Mac is not connected to it. Make sure the Mac is awake and Peering is running there."),
                isRelayFailure: false
            )
        case .identityChanged:
            return FailurePresentation(title: String(localized: "Mac identity changed"), message: detail, isRelayFailure: false)
        case .wrongMac:
            return FailurePresentation(title: String(localized: "Wrong Mac"), message: detail, isRelayFailure: false)
        case .updateThisApp:
            // The sentence is the cause's own, from ``FailureText``: one situation is told one way on every screen.
            return FailurePresentation(title: String(localized: "Update this device's app"), message: detail, isRelayFailure: false)
        case .updateTheMac:
            return FailurePresentation(title: String(localized: "Update Peering on the Mac"), message: detail, isRelayFailure: false)
        case nil:
            break
        }

        // A failure with a cause has its own sentence. One without has only RemoteCore's English, which is for the log.
        let said = model.failureCause == nil
            ? String(localized: "Peering could not connect to this Mac through Relay. Your Mac may be working normally.")
            : detail
        let nearby = String(localized: "If both devices are on the same network, search nearby and choose the Mac under Your Macs.")
        return FailurePresentation(
            title: String(localized: "Remote connection unavailable"),
            message: "\(said)\n\n\(nearby)",
            isRelayFailure: true
        )
    }

    var connectionFailureCard: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: "exclamationmark.triangle.fill")
                .foregroundStyle(ColorPalette.danger)

            VStack(alignment: .leading, spacing: 5) {
                Text(failurePresentation.title)
                    .font(.subheadline.weight(.semibold))
                Text(failurePresentation.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                failureActions
                    .padding(.top, 5)
            }

            Spacer(minLength: 0)
            Button {
                acknowledgedFailure = model.failureMessage
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .fingerTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss error")
        }
        .cardSurface()
    }
}

extension HomeTab {
    /// Retry first and blue: since a Mac that never sends its screen is no longer redialled, it is the way back. The X is the quiet way out.
    @ViewBuilder private var failureActions: some View {
        let offersRetry = model.offersRetryAfterFailure
        let offersTakeOver = model.failureCause == .anotherDeviceConnected
        let offersSearch = failurePresentation.isRelayFailure
        if offersRetry || offersTakeOver || offersSearch {
            // Side by side where they fit, stacked where a translation or a large text size makes them too wide.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { failureButtons(retry: offersRetry, takeOver: offersTakeOver, search: offersSearch) }
                VStack(alignment: .leading, spacing: 8) { failureButtons(retry: offersRetry, takeOver: offersTakeOver, search: offersSearch) }
            }
        }
    }

    @ViewBuilder private func failureButtons(retry: Bool, takeOver: Bool, search: Bool) -> some View {
        if retry {
            Button(action: retryFailedMac) { Text("Retry").noticeAction(isPrimary: true) }
                .buttonStyle(RailButtonStyle(scale: 0.97))
        }
        if takeOver {
            Button { model.takeOverTheLastMac() } label: { Text("Take over").noticeAction() }
                .buttonStyle(RailButtonStyle(scale: 0.97))
        }
        if search {
            Button { model.restartBrowsing() } label: { Text("Search nearby").noticeAction() }
                .buttonStyle(RailButtonStyle(scale: 0.97))
        }
    }

    /// The connecting screen opens out of the Mac's card, as it does for a tap on it. The failure is marked read: a Mac that can only be waited for dials nothing, and the card would stay up beside the wait.
    private func retryFailedMac() {
        let hostID = model.currentHostID
        model.connectingCover.origin = hostID.flatMap { cardFrames[$0] }
        model.connectingCover.macOrigin = hostID.flatMap { macFrames[$0] }
        acknowledgedFailure = model.failureMessage
        model.reconnectToLastHost()
    }
}

struct FailurePresentation {
    let title: String
    let message: String
    let isRelayFailure: Bool
}
