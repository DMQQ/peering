import PeeringKit
import SwiftUI

/// Over a picture that may be frozen on its last frame, from the first stall until the Mac answers again, through a move onto the relay or a redial. Takes every touch so nothing is typed or clicked into a picture the Mac no longer shows.
struct ReconnectingCard: View {
    let stage: LinkRecoveryIndicator.Stage
    let hostName: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.32).ignoresSafeArea()
            HStack(alignment: .top, spacing: 14) {
                ProgressView()
                    .tint(.white.opacity(0.85))
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.95))
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                    if let attemptText {
                        Text(attemptText)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.5))
                            .padding(.top, 2)
                    }
                }
                .contentTransition(.opacity)
                .animation(Motion.tap, value: stage)
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 20)
            .frame(maxWidth: 340, alignment: .leading)
            .glassSurface(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 18, y: 6)
            .padding(.horizontal, 24)
            .accessibilityElement(children: .combine)
        }
        .contentShape(Rectangle())
    }

    private var title: String {
        guard let hostName else { return String(localized: "Reconnecting") }
        return String(localized: "Reconnecting to \(hostName)")
    }

    private var detail: String {
        switch stage {
        case .movingToRelay:
            String(localized: "This network stopped reaching the Mac. Moving the session to Relay.")
        case .waitingForMac:
            String(localized: "Waiting for the Mac to answer. What you see may be out of date, so input is held.")
        case .redialling(_, let overRelay):
            switch overRelay {
            case true?: String(localized: "Connecting again over Relay.")
            case false?: String(localized: "Connecting again on this network.")
            case nil: String(localized: "Connecting again.")
            }
        }
    }

    private var attemptText: String? {
        guard case .redialling(let attempt, _) = stage, attempt > 1 else { return nil }
        return String(localized: "Attempt \(attempt)")
    }
}
