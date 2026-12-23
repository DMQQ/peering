import Foundation
import PeeringKit
import RemoteCore
import Security
import StoreKit
import os

let storeLog = Logger(subsystem: "pl.dmq.peering", category: "store")

@Observable
@MainActor
final class StoreManager {
    /// `nonisolated`: ``Tier`` and ``BillingPeriod`` are not main-actor types and must be able to build identifiers.
    nonisolated static let productIDStem = "pl.dmq.peering.iap"

    /// A non-consumable, bought once and never renewed. Pro only: a lifetime of unlimited relay is priced as the whole plan, not as the cheapest one. The relay repeats this identifier in `Relay/src/storekit.rs`.
    nonisolated static let lifetimeProductID = "\(productIDStem).pro.lifetime1"

    nonisolated static let paidProductIDs: Set<String> = Set(
        Tier.allCases.flatMap { tier in
            BillingPeriod.allCases.map { tier.productID(for: $0) }
        }
    ).union([lifetimeProductID])

    private(set) var products: [Product] = []
    /// Kept out of ``products``, which is the subscription ladder the period picker and cards walk.
    private(set) var lifetimeProduct: Product?
    /// True once a lifetime purchase is live, so a screen can say so instead of offering it again.
    private(set) var hasLifetime = false
    /// The best live tier, not the first: someone who moved up holds two, and the relay meters, so guessing low meters a subscriber.
    private(set) var activeTier: Tier?
    /// Not what a gate asks: false also before `Transaction.currentEntitlements` has answered. Use ``access``.
    var isPro: Bool { activeTier != nil }
    /// The plan this app states to the relay, free for anyone who has bought nothing.
    var relayPlan: RelayPlan { activeTier?.plan ?? .free }

    /// Separate from `activeTier != nil`: nil means both "bought nothing" and "not asked yet", and the no-flash rule is that difference.
    private(set) var hasReadEntitlement = false
    private(set) var isGrandfathered = StoreManager.recordedGrandfathering()
    private(set) var freeTrialDays: Int?

    /// `unknown` until ``refreshEntitlement()`` has run, read from the entitlement and not ``products``, a network fetch that can be late or never answer.
    var access: PlanAccess {
#if DEBUG
        // Ahead of the entitlement: otherwise the override would look untaken for the first moment of every launch.
        if let planOverride { return .known(planOverride) }
#endif
        return hasReadEntitlement ? .known(relayPlan) : .unknown
    }
    /// The signed transaction the relay verifies against Apple's root and meters by. Nil with nothing bought, and briefly at launch.
    private(set) var activeJWS: String?
    var isPurchasing = false
    var purchaseError: String?
    /// Separate from an empty ``products`` (still in flight): the store returned nothing. Without it the paywall spun forever.
    private(set) var productsUnavailable = false

#if DEBUG
    nonisolated static let planOverrideKey = "Peering.developerPlanOverride"

    /// A hand-picked plan for inspecting gates. It changes what the app shows and never what is sent to the relay (``relayPlan`` still reads the real entitlement).
    /// `#if DEBUG`: in install-iphone.sh builds, never in App Store builds.
    private(set) var planOverride: RelayPlan? {
        didSet {
            UserDefaults.standard.set(planOverride?.rawValue, forKey: Self.planOverrideKey)
        }
    }

    func setPlanOverride(_ plan: RelayPlan?) {
        planOverride = plan
        storeLog.notice("""
            developer plan override \(plan?.rawValue ?? "cleared", privacy: .public)
            """)
    }
#endif

    init() {
#if DEBUG
        // Read, not assigned through ``setPlanOverride(_:)``, so loading does not write back.
        planOverride = UserDefaults.standard
            .string(forKey: Self.planOverrideKey)
            .flatMap(RelayPlan.init(rawValue:))
#endif
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handleVerification(result)
            }
        }
    }

    // `nonisolated(unsafe)` so `deinit` can cancel it; written once in `init`.
    @ObservationIgnored private nonisolated(unsafe) var updatesTask: Task<Void, Never>?

    deinit {
        updatesTask?.cancel()
    }

    /// A UUID kept in the Keychain. Not a credential: it grants nothing unless it is on the relay's server-side paid list (PEERINGD_PAID_KEYS), which nothing here can add it to.
    var apiKey: String? {
        guard isPro else { return nil }
        return persistedKey()
    }

    func start() async {
        await refreshEntitlement()
        if !isGrandfathered, await Self.downloadedBeforePaywall() { isGrandfathered = true }
        // Not awaited: with no network the retries take half a minute, and the caller has more to set up.
        Task { await fetchProducts() }
    }

    /// Called on return to the front: a lapsed subscription produces no transaction, only absence from `currentEntitlements`, so a lapse under a running app kept the old plan armed.
    func rereadEntitlement() async {
        await refreshEntitlement()
    }

    enum PurchaseOutcome: Sendable, Equatable {
        case purchased
        /// Sent for approval: Ask to Buy, or a bank check. Neither a failure nor yet a purchase.
        case pending
        case cancelled
        case failed
    }

    @discardableResult
    func purchase(_ product: Product) async -> PurchaseOutcome {
        isPurchasing = true
        purchaseError = nil
        defer { isPurchasing = false }
        let analyticsProduct = Self.analyticsName(for: product.id)
        Analytics.purchaseStarted(product: analyticsProduct)
        let outcome = await performPurchase(product)
        Analytics.purchaseFinished(outcome: "\(outcome)", product: analyticsProduct)
        return outcome
    }

    /// A closed set for the event: the store's identifiers are not sent.
    nonisolated static func analyticsName(for productID: String) -> String {
        if productID == lifetimeProductID { return "pro_lifetime" }
        guard Tier.named(by: productID) == .pro else { return "other" }
        return productID.hasSuffix(BillingPeriod.yearly.identifier) ? "pro_yearly" : "pro_monthly"
    }

    private func performPurchase(_ product: Product) async -> PurchaseOutcome {
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard await handleVerification(verification) else {
                    // Never silent: the money has left the account and nothing unlocked. The sentence points at Restore.
                    purchaseError = String(localized: "The App Store could not confirm that purchase. If you were charged, use Restore purchases, and get in touch if that does not bring it back.")
                    return .failed
                }
                return .purchased
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            Analytics.failed(error, in: .purchase)
            Analytics.purchaseFailed(error, product: Self.analyticsName(for: product.id))
            purchaseError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            storeLog.error("purchase failed: \(error, privacy: .public)")
            return .failed
        }
    }

    /// Returns the outcome because the screen must tell "restored nothing" from "restored something".
    @discardableResult
    func restore() async -> Bool {
        Analytics.featureUsed(.restorePurchases)
        isPurchasing = true
        purchaseError = nil
        defer { isPurchasing = false }
        do {
            try await AppStore.sync()
            await refreshEntitlement()
            return activeTier != nil
        } catch {
            Analytics.failed(error, in: .purchase)
            purchaseError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }
    func product(for tier: Tier, period: BillingPeriod) -> Product? {
        products.first { $0.id == tier.productID(for: period) }
    }

    func priceLabel(for tier: Tier, period: BillingPeriod) -> String? {
        guard let product = product(for: tier, period: period) else { return nil }
        return "\(product.displayPrice) / \(period.name)"
    }

    /// Shorter only: a longer button label wraps on a small phone.
    func compactPriceLabel(for tier: Tier, period: BillingPeriod) -> String? {
        guard let product = product(for: tier, period: period) else { return nil }
        return "\(product.displayPrice)/\(period.shortName)"
    }

    // MARK: - Private

    private func fetchProducts() async {
        // Cleared first so a retry returns to the spinner.
        productsUnavailable = false
        let backoff = RetryBackoff()
        var retry = 0
        while true {
            if await loadProducts() { return }
            guard let delay = backoff.delay(beforeRetry: retry), !Task.isCancelled else { break }
            retry += 1
            try? await Task.sleep(for: delay)
        }
        productsUnavailable = true
    }

    /// `false` when the store could not be reached, so the caller may try again. An empty answer is the store's answer and is not retried.
    private func loadProducts() async -> Bool {
        do {
            let loaded = try await Product.products(for: Array(Self.paidProductIDs))
            // Tier order, then monthly first: the store answers by price, which reorders cards when a price changes.
            products = Tier.allCases.flatMap { tier in
                BillingPeriod.allCases.compactMap { period in
                    loaded.first { $0.id == tier.productID(for: period) }
                }
            }
            lifetimeProduct = loaded.first { $0.id == Self.lifetimeProductID }
            productsUnavailable = products.isEmpty
            freeTrialDays = await Self.freeTrialDays(of: product(for: .pro, period: .monthly))
#if DEBUG
            // Shows the trial's wording before App Store Connect has the offer. A sandbox purchase from it has no trial.
            freeTrialDays = freeTrialDays ?? 14
#endif
            return true
        } catch {
            Analytics.failed(error, in: .purchase)
            storeLog.error("product fetch failed: \(error, privacy: .public)")
            return false
        }
    }

    /// Collects the entitlement and its receipt together: the JWS belongs to one transaction, so it must be the winning tier's. `verification` is checked here for what the device unlocks; the relay checks again.
    private func refreshEntitlement() async {
        /// The signed transaction each live entitlement came with, by the tier it buys.
        var live: [Tier: String] = [:]
        var lifetimeLive = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard let tier = Tier.named(by: transaction.productID) else { continue }
            guard transaction.revocationDate == nil else { continue }
            // Off the VerificationResult, not the wrapped transaction: the JWS is Apple's signature over this checked result.
            // A lifetime receipt wins over a subscription's for the same tier: it is the one that never lapses under a running session.
            let isLifetime = transaction.productID == Self.lifetimeProductID
            if isLifetime { lifetimeLive = true }
            if isLifetime || live[tier] == nil {
                live[tier] = result.jwsRepresentation
            }
            await transaction.finish()
        }
        hasLifetime = lifetimeLive

        // The best tier, not the first: more than one can be live and the relay must hear the dearest.
        activeTier = Tier.allCases.last { live[$0] != nil }
        activeJWS = activeTier.flatMap { live[$0] }
        // Set only here. The loop runs to its end even when nothing is live, since "bought nothing" is an answer that must stop the app waiting. See ``PlanAccess``.
        hasReadEntitlement = true
    }

    /// Writes no UI state: called from `Transaction.updates` too, and a background renewal error would sit on `purchaseError` until the paywall opened.
    @discardableResult
    private func handleVerification(_ result: VerificationResult<Transaction>) async -> Bool {
        switch result {
        case .verified(let tx):
            await tx.finish()
            await refreshEntitlement()
            return true
        case .unverified(let transaction, let error):
            Analytics.receiptVerificationFailed(error, product: Self.analyticsName(for: transaction.productID))
            storeLog.error("transaction not verified: \(error, privacy: .public)")
            return false
        }
    }
}
