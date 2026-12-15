import PeeringKit
import StoreKit
import SwiftUI

/// **The one ending with nothing on screen to explain it.** The relay closes the socket the moment the allowance is spent and has no channel to say why, so without this the Mac just vanishes.
struct AllowanceSpentView: View {
    let plan: RelayPlan
    let onDismiss: () -> Void

    @Environment(StoreManager.self) private var store

    /// Nested here rather than set through ``SessionModel/paywallReason``: two sheets on one view cannot cross in the same update.
    @State private var showsPlans = false

    var body: some View {
        ZStack {
            Color.clear.pageBackdrop().ignoresSafeArea()
            TopGlow()

            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(ColorPalette.ink)
                    .frame(height: 56)

                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(DisplayFont.display(28))
                        .tracking(-1)

                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                WelcomePrimaryButton(title: String(localized: "See the plans")) { showsPlans = true }
                    .padding(.top, 4)

                Button("Not now") { onDismiss() }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $showsPlans) {
            PaywallView(reason: .upgrade, onDismiss: { showsPlans = false })
                .environment(store)
                .preferredColorScheme(.dark)
                .formSheetBackground()
        }
    }

    private var title: String {
        switch plan {
        case .free: return String(localized: "Your free relay time is used up")
        case .relay, .pro:
            // Unreachable as wired (paid plans are never cut for quota), but true rather than blank.
            return String(localized: "The relay stopped the session")
        }
    }

    private var detail: String {
        let stillFree = String(localized: "Your own network is unlimited on every plan, and still works.")
        switch plan {
        case .free:
            return String(localized: "That session went over the relay, and free's \(plan.allowanceSpelling) a day are spent. Another relayed session is refused until the allowance comes back. \(stillFree)")
        case .relay, .pro:
            return String(localized: "Your plan has no daily limit, so the relay counting this one means it read the device as free. Try again, and tell us if it keeps happening. \(stillFree)")
        }
    }
}

// MARK: - Legal

#if DEBUG
#Preview("Free allowance spent") {
    AllowanceSpentView(plan: .free, onDismiss: {})
        .previewEnvironment()
}

#Preview("Relay allowance spent") {
    AllowanceSpentView(plan: .relay, onDismiss: {})
        .previewEnvironment()
}
#endif
