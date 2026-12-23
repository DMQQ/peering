import PeeringKit
import Testing

@Suite("Dock paging")
struct DockPagingTests {
    @Test("Pages are evenly filled and keep their order")
    func pagesAreBalanced() {
        #expect(DockPaging.pages(of: Array(1...16), size: 6) == [Array(1...6), Array(7...11), Array(12...16)])
    }

    @Test("One control past a full page is not left alone on the next")
    func noOrphan() {
        #expect(DockPaging.pages(of: Array(1...7), size: 6).map(\.count) == [4, 3])
    }

    @Test("Nothing to show is no pages")
    func empty() {
        #expect(DockPaging.pages(of: [Int](), size: 6).isEmpty)
    }
}
