import Testing

@testable import PeeringKit

@Suite("Notification categories left in place when the app publishes its own")
struct AgentApprovalCategoriesTests {
    private let fixed: Set<String> = [
        AgentApprovalNotification.toolCategory,
        AgentApprovalNotification.openCategory,
        AgentApprovalNotification.yesNoCategory,
    ]

    private func question(_ approvalID: String) -> String {
        AgentApprovalNotification.categoryIdentifier(forLayout: .options(["A", "B"]), approvalID: approvalID)
    }

    @Test("a question the extension gave buttons keeps them through the app's next publish")
    func aPushedQuestionSurvivesThePublish() {
        let kept = AgentApprovalNotification.categoriesLeftInPlace(
            registered: fixed.union([question("pushed"), question("local")]),
            owned: fixed.union([question("local")]),
            retired: []
        )

        #expect(kept == [question("pushed")])
    }

    @Test("the app's own definition stands in for a registered one of the same name")
    func anOwnedCategoryIsNotCarriedOver() {
        let kept = AgentApprovalNotification.categoriesLeftInPlace(
            registered: fixed.union([question("local")]),
            owned: fixed.union([question("local")]),
            retired: []
        )

        #expect(kept.isEmpty)
    }

    @Test("a question answered or replaced leaves, whoever registered it")
    func aRetiredQuestionLeaves() {
        let kept = AgentApprovalNotification.categoriesLeftInPlace(
            registered: fixed.union([question("answered"), question("waiting")]),
            owned: fixed,
            retired: [question("answered")]
        )

        #expect(kept == [question("waiting")])
    }

    @Test("only a question's category is carried over, never one the app does not recognise")
    func anUnknownCategoryIsNotCarriedOver() {
        let kept = AgentApprovalNotification.categoriesLeftInPlace(
            registered: fixed.union(["someone.elses.category"]),
            owned: [],
            retired: []
        )

        #expect(kept.isEmpty)
    }
}
