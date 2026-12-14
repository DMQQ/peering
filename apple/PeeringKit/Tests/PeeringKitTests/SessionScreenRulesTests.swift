import Testing

@testable import PeeringKit

@Suite("Panel height")
struct PanelHeightTests {
    @Test("a panel shorter than the ceiling keeps its own height and is not measured again")
    func shortPanelKeepsItsHeight() {
        var askedForCapped = false
        let height = PanelHeight.resolve(natural: 240, ceiling: 500) { askedForCapped = true; return 500 }
        #expect(height == 240)
        #expect(!askedForCapped)
    }

    @Test("a panel exactly at the ceiling is not capped")
    func panelAtCeiling() {
        #expect(PanelHeight.resolve(natural: 500, ceiling: 500) { 0 } == 500)
    }

    @Test("a panel taller than the ceiling stands at the ceiling")
    func tallPanelIsCapped() {
        #expect(PanelHeight.resolve(natural: 900, ceiling: 500) { 500 } == 500)
    }

    @Test("a capped measurement that still overshoots is held to the ceiling")
    func overshootIsHeld() {
        #expect(PanelHeight.resolve(natural: 900, ceiling: 500) { 640 } == 500)
    }
}

@Suite("Agents empty state")
struct AgentsEmptyStateTests {
    @Test("shown when neither the phone nor the Mac has a conversation")
    func shownWhenNothingExists() {
        #expect(AgentsEmptyState.shows(phoneChatCount: 0, macConversationCount: 0))
    }

    @Test("hidden when the Mac has conversations, even with no chat started here")
    func hiddenOverMacConversations() {
        #expect(!AgentsEmptyState.shows(phoneChatCount: 0, macConversationCount: 3))
    }

    @Test("hidden when a chat was started from the phone")
    func hiddenOverPhoneChats() {
        #expect(!AgentsEmptyState.shows(phoneChatCount: 1, macConversationCount: 0))
    }
}
