import Foundation
import Testing
@testable import RemoteCore

struct AgentRoutineWireTests {
    @Test func aRoutineSavedBeforeTheNotifyFieldDecodesAsUnset() throws {
        let routine = AgentRoutine(
            name: "Old", agentID: "claude", directory: "/tmp", prompt: "Go.",
            schedule: .every(minutes: 60), permissionMode: .plan
        )
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(routine)) as? [String: Any])
        object.removeValue(forKey: "notifiesWhenDone")
        let decoded = try JSONDecoder().decode(AgentRoutine.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.notifiesWhenDone == nil)
    }
}
