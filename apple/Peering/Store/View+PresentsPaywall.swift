import PeeringKit
import StoreKit
import SwiftUI

extension View {
    /// **Attached in more than one place on purpose.** Locks live inside sheets (the terminal, its deck, the file browser), and a paywall presented from the root while a sheet is up is refused by UIKit in silence, like an ignored tap.
    func presentsPaywall(_ model: SessionModel) -> some View {
        sheet(isPresented: Binding(
            get: { model.paywallReason != nil },
            set: { if !$0 { model.paywallReason = nil } }
        )) {
            PaywallView(reason: model.paywallReason ?? .upgrade) { model.paywallReason = nil }
                .environment(model.storeManager)
                .preferredColorScheme(.dark)
                .presentationDetents([.fraction(0.6)])
                .presentationSizing(.form)
        }
    }
}
