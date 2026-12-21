import Testing

@testable import PeeringKit

@Suite("Grouping the dock")
struct DockPagingTests {
    @Test("excluded items leave, and a group with nothing left is gone")
    func excludedItemsAndEmptyGroups() {
        let groups = DockPaging.groups(of: [[1, 2], [3, 4], [5]], excluding: [3, 4])
        #expect(groups == [[1, 2], [5]])
    }

    @Test("groups keep their order and are never merged")
    func groupsStayApart() {
        #expect(DockPaging.groups(of: [[1, 2, 3], [4, 5], [6]]) == [[1, 2, 3], [4, 5], [6]])
    }
}
