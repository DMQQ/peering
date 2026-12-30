import Foundation
import Testing
@testable import RemoteCore

@Suite("CommandCoalescer order")
struct CoalescerOrderTests {
    private final class Recorder: @unchecked Sendable {
        /// Guards `commands`.
        private let lock = NSLock()
        private var commands: [RemoteCommand] = []
        let firstMoveArrived = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)

        var recorded: [RemoteCommand] { lock.withLock { commands } }

        func record(_ command: RemoteCommand) {
            if case .mouseMove = command {
                firstMoveArrived.signal()
                release.wait()
            }
            lock.withLock { commands.append(command) }
        }
    }

    @Test("a click made while a batch is still being sent does not overtake it")
    func clickDoesNotOvertake() {
        let recorder = Recorder()
        let coalescer = CommandCoalescer(interval: 60) { recorder.record($0) }
        // Spends the one immediate send, so the next two wait in the queue.
        coalescer.enqueue(.scroll(dx: 0, dy: 0))
        coalescer.enqueue(.mouseMove(to: NormalizedPoint(x: 0.5, y: 0.5)))
        coalescer.enqueue(.scroll(dx: 1, dy: 1))
        DispatchQueue.global().async {
            coalescer.flush()
            recorder.finished.signal()
        }
        recorder.firstMoveArrived.wait()
        coalescer.enqueue(.mouseDown(button: .left))
        recorder.release.signal()
        recorder.finished.wait()
        #expect(recorder.recorded == [
            .scroll(dx: 0, dy: 0), .mouseMove(to: NormalizedPoint(x: 0.5, y: 0.5)), .scroll(dx: 1, dy: 1), .mouseDown(button: .left),
        ])
        coalescer.stop()
    }
}
