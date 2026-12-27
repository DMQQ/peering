import Foundation
import RemoteCore
import Testing
@testable import PeeringKit

/// What a redial finds when the session it replaces left a capture start behind, decided by the record and the audience together as the video coordinator holds them.
struct CaptureAttachAdoptionTests {
    private final class Connection {}

    private let display = CaptureSource.display(1)
    private let terminal = CaptureSource.application(16_430)

    /// Four redials in a row each waited on one start that took 94 seconds: none may begin another.
    @Test func aRedialAdoptsTheStartTheReplacedSessionBegan() {
        var record = CaptureRecord()
        var audience = VideoAudience<Connection>()
        let first = Connection()
        let redial = Connection()

        record.choose(display)
        audience.connected(first, described: false)
        // The start is still under way when the phone gives up and dials again.
        #expect(audience.closed(first) == .waiting)
        audience.connected(redial, described: false)
        record.choose(display)
        record.started(display)

        #expect(record.startDecision(for: record.attachTarget(default: display), pipelineHolds: display, formatMatches: true) == .alreadyCapturing)
        #expect(audience.described() === redial)
    }

    @Test func aRedialThatAsksForAnotherSourceStartsThatOne() {
        var record = CaptureRecord()
        record.choose(display)
        record.started(display)
        record.choose(terminal)

        #expect(record.startDecision(for: record.attachTarget(default: display), pipelineHolds: display, formatMatches: true) == .start)
    }

    /// The ask in a hello is recorded before the attach reads its target, so what an earlier session left chosen is not started first.
    @Test func theSourceAskedForAtTheHelloIsTheAttachTarget() {
        var record = CaptureRecord()
        record.choose(terminal)
        record.choose(display)

        #expect(record.attachTarget(default: terminal) == display)
    }
}
