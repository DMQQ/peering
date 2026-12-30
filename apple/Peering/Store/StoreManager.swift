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
    /// `loading` until ``refreshEntitlement()`` has run. Read from `Transaction.currentEntitlements` and not ``products``, a network fetch that can be late or never answer.
    private var storeReading: Entitlement.StoreReading = .loading
    private var installReading: Entitlement.InstallReading = StoreManager.recordedInstallReading()
    private(set) var freeTrialDays: Int?

    /// The one answer to who paid. Nothing else here is to be combined into a gate.
    var entitlement: Entitlement {
#if DEBUG
        Entitlement(store: storeReading, install: installReading, planOverride: planOverride)
#else
        Entitlement(store: storeReading, install: installReading)
#endif
    }
    /// The signed transaction the relay verifies against Apple's root and meters by. Nil with nothing bought, and briefly at launch.
    private(set) var activeJWS: String?
    var isPurchasing = false
    var purchaseError: String?
    /// Separate from an empty ``products`` (still in flight): the store returned nothing. Without it the paywall spun forever.
    private(set) var productsUnavailable = false

#if DEBUG
    nonisolated static let planOverrideKey = "Peering.developerPlanOverride"

    /// A hand-picked plan for inspecting gates. It changes what the app shows and never what is sent to the relay (``Entitlement/planStatedToRelay`` still reads the real purchase).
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

    /// Not observed: ``persistedKey()`` writes it while a view may be reading ``apiKey``.
    @ObservationIgnored var relayKey = RelayKeyMemory()

    /// A UUID kept in the Keychain. Not a credential: it grants nothing unless it is on the relay's server-side paid list (PEERINGD_PAID_KEYS), which nothing here can add it to.
    var apiKey: String? {
        guard entitlement.provenPlan != nil else { return nil }
        return persistedKey()
    }

    func start() async {
        await refreshEntitlement()
        // Asked again on every start until it says yes. The last answer stands while it is asked, so a retry never reopens a gate.
        if installReading != .predatesPaywall { installReading = await Self.downloadedInstallReading() }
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
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            Analytics.failed(error, in: .purchase)
            Analytics.purchaseFailed(error, product: Self.analyticsName(for: product.id))
            purchaseError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            storeLog.error("purchase failed: \(error, privacy: .public)")
            return .failed
        }
    }

    enum RestoreOutcome: Sendable, Equatable {
        case restored
        case nothingToRestore
        /// The person closed the App Store's sign-in. StoreKit throws it with words of its own ("Request Canceled"), which are not an error to show.
        case cancelled
        case failed
    }

    @discardableResult
    func restore() async -> RestoreOutcome {
        Analytics.featureUsed(.restorePurchases)
        isPurchasing = true
        purchaseError = nil
        defer { isPurchasing = false }
        do {
            try await AppStore.sync()
            await refreshEntitlement()
            return entitlement.provenPlan != nil ? .restored : .nothingToRestore
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            Analytics.failed(error, in: .purchase)
            purchaseError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return .failed
        }
    }
    func product(for tier: Tier, period: BillingPeriod) -> Product? {
        products.first { $0.id == tier.productID(for: period) }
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
            return true
        } catch {
            Analytics.failed(error, in: .purchase)
            storeLog.error("product fetch failed: \(error, privacy: .public)")
            return false
        }
    }

    /// The plan and its receipt are read together by ``Entitlement/StoreHolding``, so the receipt is the stated plan's. Verification is checked here for what the device unlocks; the relay checks again.
    private func refreshEntitlement() async {
        var held: [Entitlement.HeldPurchase] = []
        for await result in Transaction.currentEntitlements {
            let transaction = result.unsafePayloadValue
            var isVerified = false
            if case .verified = result { isVerified = true }
            let purchase = Entitlement.HeldPurchase(
                plan: Tier.named(by: transaction.productID)?.paidPlan,
                isLifetime: transaction.productID == Self.lifetimeProductID,
                isVerified: isVerified,
                isRevoked: transaction.revocationDate != nil,
                // Off the VerificationResult, not the wrapped transaction: the JWS is Apple's signature over this checked result.
                receipt: result.jwsRepresentation
            )
            held.append(purchase)
            if purchase.isLive { await transaction.finish() }
        }
        // Set only here. The loop runs to its end even when nothing is held, since "bought nothing" is an answer that must stop the app waiting.
        let holding = Entitlement.StoreHolding(held)
        storeReading = holding.reading
        activeJWS = holding.receipt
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
