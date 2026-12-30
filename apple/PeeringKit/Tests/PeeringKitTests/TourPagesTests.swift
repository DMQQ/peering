import Testing

@testable import PeeringKit

@Suite("The first-run tour's pages")
struct TourPagesTests {
    @Test("someone who buys on the paywall stays on it, as the last page")
    func buyingKeepsThePageBoughtOn() {
        let pages = TourPages(steps: 6, owesPaywall: false, reachedPaywall: true, hasBought: true)
        #expect(pages.isPaywall(6))
        #expect(pages.isLast(6))
    }

    @Test("a subscriber the store recognises before the end is never shown the paywall")
    func aSubscriberSkipsThePaywall() {
        let pages = TourPages(steps: 6, owesPaywall: false, reachedPaywall: false, hasBought: true)
        #expect(!pages.endsOnPaywall)
        #expect(pages.isLast(5))
    }

    /// The paywall has no way past it, so someone who turns out not to owe it cannot be left there.
    @Test("someone found to owe nothing while on the paywall is let out by the next tap")
    func owingNothingEndsTheTour() {
        let pages = TourPages(steps: 6, owesPaywall: false, reachedPaywall: true, hasBought: false)
        #expect(!pages.isPaywall(6))
        #expect(pages.isLast(6))
    }

    @Test("someone who owes it gets the paywall after the last step")
    func owingAddsThePaywall() {
        let pages = TourPages(steps: 6, owesPaywall: true, reachedPaywall: false, hasBought: false)
        #expect(!pages.isLast(5))
        #expect(pages.isPaywall(6))
        #expect(pages.isLast(6))
    }
}
