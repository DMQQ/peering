import Foundation
import Testing
@testable import RemoteCore

@Suite("CommandCoalescer order")
struct CoalescerOrderTests {
    private final class Recorder: @unchecked Sendable {
        /// Guards `names`.
        private let lock = NSLock()
        private var names: [String] = []
        let firstMoveArrived = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let finished = DispatchSemaphore(value: 0)

        var recorded: [String] { lock.withLock { names } }

        func record(_ command: RemoteCommand) {
            let name: String
            switch command {
            case .mouseMove: name = "move"
            case .scroll: name = "scroll"
            case .mouseDown: name = "down"
            default: name = "other"
            }
            if name == "move", !recorded.contains("move") {
                firstMoveArrived.signal()
                release.wait()
            }
            lock.withLock { names.append(name) }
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
        #expect(recorder.recorded == ["scroll", "move", "scroll", "down"])
        coalescer.stop()
    }
}
