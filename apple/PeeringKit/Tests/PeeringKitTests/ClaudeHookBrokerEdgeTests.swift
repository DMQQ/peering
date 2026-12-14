import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct ClaudeHookBrokerEdgeTests {
    private final class Recorder: @unchecked Sendable {
        private let lock = NSLock()
        private var _pushes: [(title: String, action: RelayPushAction?)] = []
        private var _replies: [Data?] = []
        private var _delays: [Int] = []

        var pushes: [(title: String, action: RelayPushAction?)] { lock.withLock { _pushes } }
        var replies: [Data?] { lock.withLock { _replies } }
        var delays: [Int] { lock.withLock { _delays } }

        func push(_ title: String, _ action: RelayPushAction?) { lock.withLock { _pushes.append((title, action)) } }
        func reply(_ data: Data?) { lock.withLock { _replies.append(data) } }
        func delay(_ seconds: Int) { lock.withLock { _delays.append(seconds) } }
    }

    private let recorder = Recorder()

    private func broker() -> ClaudeHookBroker {
        let recorder = recorder
        return ClaudeHookBroker(
            tokens: { ["t1"] },
            push: { _, title, _, action in recorder.push(title, action) },
            schedule: { seconds, _ in recorder.delay(seconds) }
        )
    }

    private func handle(_ broker: ClaudeHookBroker, _ event: ClaudeHookEvent) {
        let recorder = recorder
        broker.handle(event) { recorder.reply($0) }
    }

    private func permission(sessionID: String) -> ClaudeHookEvent {
        ClaudeHookEvent(kind: .permissionRequest, sessionID: sessionID, directory: "/work/app", toolName: "Bash", detail: "ls", message: nil)
    }

    @Test func choosingFromTheNotificationAnswersTheHookWithNothing() throws {
        let broker = broker()
        handle(broker, permission(sessionID: UUID().uuidString))
        let approvalID = try #require(recorder.pushes.first?.action?.approvalID)
        #expect(broker.resolve(approvalID: approvalID, decision: .choose(["a"])))
        #expect(recorder.replies.count == 1)
        #expect(recorder.replies.first == .some(nil))
    }

    @Test func anEventOfAnUnknownKindIsAnsweredAtOnceAndNeverPushed() {
        let broker = broker()
        handle(broker, ClaudeHookEvent(kind: .other("SubagentStop"), sessionID: "s", directory: nil, toolName: nil, detail: nil, message: nil))
        #expect(recorder.replies.count == 1)
        #expect(recorder.pushes.isEmpty)
    }

    @Test func aStopFromAHookThatKeepsClaudeGoingIsNotPushed() {
        let broker = broker()
        handle(broker, ClaudeHookEvent(kind: .stop, sessionID: "s", directory: "/work/app", toolName: nil, detail: nil, message: nil, stopHookActive: true))
        #expect(recorder.pushes.isEmpty)
        #expect(recorder.replies.count == 1)
    }

    @Test func aSessionIDThatIsNotAUUIDStillGivesTheActionAValidOne() throws {
        let broker = broker()
        handle(broker, permission(sessionID: "not-a-uuid"))
        let action = try #require(recorder.pushes.first?.action)
        #expect(UUID(uuidString: action.sessionID) != nil)
    }

    @Test func aSessionIDThatIsAUUIDIsCarriedThroughNormalised() throws {
        let broker = broker()
        let id = UUID()
        handle(broker, permission(sessionID: id.uuidString.lowercased()))
        #expect(recorder.pushes.first?.action?.sessionID == id.uuidString)
    }

    @Test func everyHeldRequestGetsItsOwnApprovalAndIsAnsweredOnlyByIt() throws {
        let broker = broker()
        handle(broker, permission(sessionID: UUID().uuidString))
        handle(broker, permission(sessionID: UUID().uuidString))
        let ids = recorder.pushes.compactMap { $0.action?.approvalID }
        #expect(Set(ids).count == 2)
        #expect(broker.resolve(approvalID: ids[1], decision: .deny))
        #expect(recorder.replies.count == 1)
        #expect(broker.resolve(approvalID: ids[0], decision: .allow))
        #expect(recorder.replies.count == 2)
    }

    @Test func anApprovalIDThatWasNeverHeldIsRefused() {
        #expect(!broker().resolve(approvalID: "nobody", decision: .allow))
    }

    @Test func theHoldEndsTenSecondsBeforeTheHooksOwnTimeout() {
        let broker = broker()
        handle(broker, permission(sessionID: UUID().uuidString))
        #expect(recorder.delays == [ClaudeHookSettings.permissionTimeoutSeconds - 10])
        #expect(ClaudeHookBroker.holdSeconds == ClaudeHookSettings.permissionTimeoutSeconds - 10)
        #expect(ClaudeHookBroker.holdSeconds > 0)
    }
}
