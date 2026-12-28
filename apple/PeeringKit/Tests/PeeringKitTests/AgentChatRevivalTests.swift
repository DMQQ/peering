import Testing

@testable import PeeringKit

@Suite("Sending to a chat uses its CLI, starts one, or does nothing, and a chat no longer held is never given one")
struct AgentChatRevivalTests {
    @Test func aChatWhoseCLIIsRunningUsesIt() {
        #expect(AgentChatRevival.decide(isHeld: true, adapterLive: true, namedByCLI: true, hasHistory: true) == .useLive)
        #expect(AgentChatRevival.decide(isHeld: true, adapterLive: true, namedByCLI: false, hasHistory: true) == .useLive)
    }

    @Test func aChatWithNoProcessWhoseCLINamedTheSessionStartsOneThatResumesIt() {
        #expect(AgentChatRevival.decide(isHeld: true, adapterLive: false, namedByCLI: true, hasHistory: true) == .start)
    }

    @Test func aChatThatHasNotTalkedYetStartsItsFirstProcess() {
        #expect(AgentChatRevival.decide(isHeld: true, adapterLive: false, namedByCLI: false, hasHistory: false) == .start)
    }

    /// A new process would start with no memory of what was said.
    @Test func aChatThatTalkedAndWasNeverNamedCannotBeContinued() {
        #expect(AgentChatRevival.decide(isHeld: true, adapterLive: false, namedByCLI: false, hasHistory: true) == .nothing)
    }

    /// The close took it out of the table before stopping its CLI, so whatever still holds the chat finds nothing to start or to use.
    @Test func aChatClosedOrEvictedIsGivenNoCLIWhateverElseIsTrueOfIt() {
        for adapterLive in [true, false] {
            for namedByCLI in [true, false] {
                for hasHistory in [true, false] {
                    let decision = AgentChatRevival.decide(
                        isHeld: false, adapterLive: adapterLive, namedByCLI: namedByCLI, hasHistory: hasHistory
                    )
                    #expect(decision == .nothing, "live \(adapterLive), named \(namedByCLI), history \(hasHistory)")
                }
            }
        }
    }
}
