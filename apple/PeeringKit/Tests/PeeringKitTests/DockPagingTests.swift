import Testing

@testable import PeeringKit

@Suite("Paging the dock by group")
struct DockPagingTests {
    @Test("a page never holds two groups, even when the first group leaves holes")
    func aPageHoldsOneGroup() {
        let pages = DockPaging.pages(of: [[1, 2, 3], [4, 5], [6]], capacity: 5)
        #expect(pages.map(\.items) == [[1, 2, 3], [4, 5], [6]])
        #expect(pages.map(\.group) == [0, 1, 2])
    }

    @Test("a group longer than a page continues on the next, and only its first page starts a group")
    func aLongGroupSpillsOver() {
        let pages = DockPaging.pages(of: [[1, 2], [3, 4, 5, 6, 7]], capacity: 3)
        #expect(pages.map(\.items) == [[1, 2], [3, 4, 5], [6, 7]])
        #expect(pages.map(\.startsGroup) == [false, true, false])
    }

    @Test("excluded items leave, and a group with nothing left makes no page and no divider")
    func excludedItemsAndEmptyGroups() {
        let pages = DockPaging.pages(of: [[1, 2], [3, 4], [5]], capacity: 5, excluding: [3, 4])
        #expect(pages.map(\.items) == [[1, 2], [5]])
        #expect(pages.map(\.startsGroup) == [false, true])
    }
}
