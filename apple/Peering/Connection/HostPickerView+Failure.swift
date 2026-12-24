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
                    message: String(localized: "Nothing is registered with the relay under \(pairingID). Check that the whole ID was copied or scanned from the Mac, and that the Mac is awake with Peering running."),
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
            return FailurePresentation(
                title: String(localized: "Update this device's app"),
                message: String(localized: "The Mac is running a newer version of Peering than this app. Update Peering from the App Store, then connect again."),
                isRelayFailure: false
            )
        case .updateTheMac:
            return FailurePresentation(
                title: String(localized: "Update Peering on the Mac"),
                message: String(localized: "The Mac is running an older version of Peering than this app. Update it there, then pair again."),
                isRelayFailure: false
            )
        case nil:
            break
        }

        return FailurePresentation(
            title: String(localized: "Remote connection unavailable"),
            message: String(localized: "Peering could not complete the connection through the relay. Your Mac may be working normally. If both devices are nearby, put them on the same network and connect from Nearby.\n\nDetail: \(detail)"),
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

                if model.failureCause == .anotherDeviceConnected {
                    Button("Take over") { model.takeOverTheLastMac() }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }

                if failurePresentation.isRelayFailure {
                    Button("Search nearby") { model.restartBrowsing() }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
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

struct FailurePresentation {
    let title: String
    let message: String
    let isRelayFailure: Bool
}
