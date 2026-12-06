import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

// MARK: - Activity Tab

struct ActivityTab: View {
    @Environment(SessionModel.self) var model
    @Environment(SSHModel.self) var servers

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackdrop()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        TabScreenHeader(
                            String(localized: "Sessions"),
                            detail: String(localized: "Recent sessions and relay use.")
                        )
                        if model.storeManager.access.showsRelayAllowance {
                            relayCard
                        }
                        recentConnectionsCard
                    }
                    .adaptiveContentColumn()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.top, 16)
                    .padding(.bottom, 36)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: Relay card

    private var relayCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Controls.sectionLabel(String(localized: "Relay"), systemImage: "network")
            }
            .foregroundStyle(.secondary)

            Button(action: openUpgradePaywall) {
                relayMeterDetail
                    .contentShape(Rectangle())
            }
            .buttonStyle(RailButtonStyle(scale: 0.99))
        }
        .cardSurface()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var relayMeterDetail: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("Free relay time")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(relayRemainingLabel)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(relayAllowanceIsLow ? ColorPalette.caution : .secondary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 6)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(relayAllowanceIsLow ? ColorPalette.caution : ColorPalette.accent)
                        .frame(
                            width: geo.size.width * (model.relayAllowanceRemainingFraction ?? 0),
                            height: 6
                        )
                        .animation(.easeInOut(duration: 0.6), value: model.relayAllowanceRemainingFraction)
                }
            }
            .frame(height: 6)

            HStack {
                Label(relayBandwidth, systemImage: "arrow.down.circle")
                Spacer()
                // The relay's rolling 24 hours, not a calendar day or the 30-day history limit.
                Text("last 24 hours")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Text("Your allowance is measured in relay time, not a fixed number of sessions. What is shown here is estimated from the sessions recorded on this device.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            if relayAllowanceIsLow {
                upgradeCallToAction
                    .padding(.top, 2)
            }
        }
    }

    /// A label rather than a Button: it sits inside the card's button, and a nested button's outer target wins.
    private var upgradeCallToAction: some View {
        HStack(spacing: 7) {
            Text("Upgrade to \(recommendedTierName)")
            Image(systemName: "arrow.right")
                .font(.caption.weight(.bold))
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(ColorPalette.onInk)
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .background(ColorPalette.ink, in: Capsule())
    }

    /// One near-out state rather than two ambers: the words distinguish nearly from gone and the colour only says to look. The threshold is the constant the app's offer uses. `nil` is an unmetered plan.
    private var relayAllowanceIsLow: Bool {
        guard let fraction = model.relayAllowanceRemainingFraction else { return false }
        return fraction <= SessionOfferPolicy.lowRelayAllowanceFraction
    }

    /// Two paywall reasons, the same two ``SessionModel`` picks between: one names the minutes left, the other explains the relay.
    private func openUpgradePaywall() {
        if relayAllowanceIsLow, let remaining = model.relaySecondsRemainingEstimate {
            switch SessionOfferPolicy.lowAllowanceReason(
                estimate: remaining,
                report: model.relayRemainingSecondsFromRelay,
                now: Date()
            ) {
            case .quotaExhausted: model.paywallReason = .quotaExhausted
            case .runningLow(let left): model.paywallReason = .runningLow(remaining: left)
            case .firstSession: model.paywallReason = .upgrade
            }
        } else {
            model.paywallReason = .upgrade
        }
    }

    /// Read off the recommended tier so the button names the rung the paywall opens on.
    private var recommendedTierName: String {
        StoreManager.Tier.pro.name
    }

    /// The arithmetic lives in ``RelayTime``, shared with the paywall so both screens spell the figure the same way. `nil` is an unmetered plan.
    private var relayRemainingLabel: String {
        guard let remaining = model.relaySecondsRemainingEstimate else { return String(localized: "Unlimited") }
        return RelayTime.label(remaining) + " left"
    }

    private var relayBandwidth: String {
        String(localized: "\(ByteCountFormatter.string(fromByteCount: model.relayVideoBytesThisPeriod, countStyle: .file)) received")
    }
}

func spokenSeconds(_ seconds: TimeInterval) -> String {
    Duration.seconds(Int(seconds.rounded())).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow))
}
