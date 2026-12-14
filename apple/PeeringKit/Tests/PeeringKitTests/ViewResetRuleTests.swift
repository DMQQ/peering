import Testing

@testable import PeeringKit

struct ViewResetRuleTests {
    @Test("another display resets the zoom")
    func anotherDisplayResets() {
        #expect(ViewResetRule.sourceChangeResets(from: "display:1", to: "display:2"))
    }

    @Test("a window after a display resets the zoom")
    func aWindowResets() {
        #expect(ViewResetRule.sourceChangeResets(from: "display:1", to: "window:42"))
    }

    @Test("asking for what is already shown does not reset")
    func sameSourceDoesNotReset() {
        #expect(!ViewResetRule.sourceChangeResets(from: "display:1", to: "display:1"))
    }

    @Test("an arrangement on either side is left to its own transition")
    func arrangementIsLeftAlone() {
        #expect(!ViewResetRule.sourceChangeResets(from: "mosaic:abc", to: "display:1"))
        #expect(!ViewResetRule.sourceChangeResets(from: "display:1", to: "mosaic:abc"))
    }

    @Test("the first source of a session resets nothing worth keeping, so it counts as a change")
    func firstSourceCounts() {
        #expect(ViewResetRule.sourceChangeResets(from: nil, to: "display:1"))
    }
}
