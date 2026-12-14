import Testing

@testable import PeeringKit

@Suite("Telling a person the dock scrolls")
struct DockPagingHintTests {
    private let pages = ["a", "b", "c"]

    @Test("the first page has more behind its trailing edge only")
    func firstPage() {
        #expect(DockPagingHint(pageIDs: pages, current: "a") == DockPagingHint(pageIDs: pages, current: nil))
        let hint = DockPagingHint(pageIDs: pages, current: nil)
        #expect(!hint.hasPrevious)
        #expect(hint.hasNext)
    }

    @Test("a middle page has more on both edges")
    func middlePage() {
        let hint = DockPagingHint(pageIDs: pages, current: "b")
        #expect(hint.hasPrevious)
        #expect(hint.hasNext)
    }

    @Test("the last page has more behind its leading edge only")
    func lastPage() {
        let hint = DockPagingHint(pageIDs: pages, current: "c")
        #expect(hint.hasPrevious)
        #expect(!hint.hasNext)
    }

    @Test("a dock with one page, or a page that is gone, shows no edge")
    func nothingToReveal() {
        #expect(DockPagingHint(pageIDs: ["a"], current: "a") == DockPagingHint(pageIDs: ["a"], current: nil))
        #expect(!DockPagingHint(pageIDs: ["a"], current: nil).hasNext)
        #expect(!DockPagingHint(pageIDs: pages, current: "gone").hasPrevious)
    }

    @Test("the nudge runs once, on the first page, when there is another page")
    func nudgeRules() {
        #expect(DockPagingHint.shouldNudge(pageCount: 2, alreadyShown: false, isOnFirstPage: true))
        #expect(!DockPagingHint.shouldNudge(pageCount: 1, alreadyShown: false, isOnFirstPage: true))
        #expect(!DockPagingHint.shouldNudge(pageCount: 2, alreadyShown: true, isOnFirstPage: true))
        #expect(!DockPagingHint.shouldNudge(pageCount: 2, alreadyShown: false, isOnFirstPage: false))
    }
}
