import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite struct AgentPlanModeTests {
    @Test func manualModeIsWhatTheCLICallsItsDefault() {
        #expect(AgentPermissionMode.manual.claudeCLIName == "default")
    }

    @Test func theProposedPlanIsTheCardsBody() {
        let call = AgentClaudeStream.call(id: "t", name: "ExitPlanMode", input: ["plan": "1. Read\n2. Edit"])
        #expect(call.title == "Plan")
        #expect(call.detail == "1. Read\n2. Edit")
    }

    @Test func planModeAsAnOlderPhoneSpellsItDecodes() throws {
        #expect(try JSONDecoder().decode([AgentPermissionMode].self, from: Data(#"["plan"]"#.utf8)) == [.plan])
    }
}
