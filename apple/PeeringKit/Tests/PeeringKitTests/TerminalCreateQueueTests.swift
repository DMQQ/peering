import Foundation
import Testing

@testable import PeeringKit

@Suite("Matching new shells to what was asked of them")
struct TerminalCreateQueueTests {
    private typealias Intent = TerminalCreateQueue.Intent

    @Test("each shell gets what its own request asked for, in the order the requests left")
    func intentsAreAnsweredInOrder() {
        var queue = TerminalCreateQueue()
        queue.sent(Intent(directory: "/projects/app"))
        queue.sent(Intent(command: "./build.sh"))

        #expect(queue.answered() == Intent(directory: "/projects/app"))
        #expect(queue.answered() == Intent(command: "./build.sh"))
    }

    @Test("a plain shell asked for between two others does not take a neighbour's folder or command")
    func aPlainShellKeepsItsPlace() {
        var queue = TerminalCreateQueue()
        queue.sent(Intent(directory: "/projects/app"))
        queue.sent(Intent())
        queue.sent(Intent(command: "claude"))

        #expect(queue.answered() == Intent(directory: "/projects/app"))
        #expect(queue.answered() == Intent())
        #expect(queue.answered() == Intent(command: "claude"))
    }

    @Test("a shell nobody here asked for is given nothing")
    func anUnaskedShellGetsNothing() {
        var queue = TerminalCreateQueue()

        #expect(queue.answered() == nil)
    }

    @Test("a create the Mac refused takes its own intent with it, so the next shell does not inherit it")
    func aFailedCreateConsumesItsIntent() {
        var queue = TerminalCreateQueue()
        queue.sent(Intent(directory: "/projects/app"))
        queue.sent(Intent(command: "./build.sh"))

        _ = queue.answered()

        #expect(queue.answered() == Intent(command: "./build.sh"))
        #expect(queue.answered() == nil)
    }

    @Test("what was asked on a connection that ended is not handed to a shell of the next one")
    func aNewConnectionStartsEmpty() {
        var queue = TerminalCreateQueue()
        queue.sent(Intent(directory: "/projects/app", command: "./build.sh"))

        queue.forgetAll()

        #expect(queue.answered() == nil)
    }

    @Test("a failure naming no shell answers a create")
    func aNamelessFailureIsACreateFailure() {
        #expect(TerminalCreateQueue.failureAnswersCreate(naming: nil, known: [UUID()]))
    }

    @Test("a failure naming a shell this phone was never told of answers a create: the Mac made it and could not start it")
    func aFailureForAnUnannouncedShellIsACreateFailure() {
        #expect(TerminalCreateQueue.failureAnswersCreate(naming: UUID(), known: [UUID()]))
    }

    @Test("a failure naming a shell this phone holds is about that shell, and leaves the creates alone")
    func aFailureForAKnownShellIsNotACreateFailure() {
        let held = UUID()

        #expect(TerminalCreateQueue.failureAnswersCreate(naming: held, known: [held, UUID()]) == false)
    }
}
