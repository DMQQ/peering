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

@Suite("Nearby listing")
struct NearbyListingTests {
    @Test("a paired Mac found nearby is listed only under Trusted Macs")
    func pairedMacsAreLeftOut() {
        #expect(NearbyListing.listed(found: ["mac-a", "mac-b"], paired: ["mac-a"]) == ["mac-b"])
    }

    @Test("unpaired Macs keep the order the search found them in")
    func orderIsKept() {
        #expect(NearbyListing.listed(found: ["c", "a", "b"], paired: []) == ["c", "a", "b"])
    }

    @Test("the search line shows while searching and while something is listed")
    func statusShows() {
        #expect(NearbyListing.showsSearchStatus(foundCount: 0, listedCount: 0))
        #expect(NearbyListing.showsSearchStatus(foundCount: 2, listedCount: 1))
    }

    @Test("the search line hides when every Mac found is already paired")
    func statusHidesOverEmptyList() {
        #expect(!NearbyListing.showsSearchStatus(foundCount: 1, listedCount: 0))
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
