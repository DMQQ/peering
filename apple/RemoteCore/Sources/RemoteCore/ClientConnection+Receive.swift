import Foundation
import Network

extension ClientConnection {
    // MARK: - Receive

    func receiveNext() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) {
            [weak self] data, _, isComplete, error in
            guard let self else { return }

            if let data, !data.isEmpty {
                let frames: [Frame]
                do {
                    frames = try appendAndDrain(data)
                } catch {
                    // Unrecoverable: torn down rather than resynchronised onto a guess.
                    transportLog.error("framing failed: \(String(describing: error), privacy: .public)")
                    let failure = Failure.transport(from: error)
                    connection?.cancel()
                    finish(failure)
                    return
                }
                let handler = lock.withLock { _onFrame }
                for frame in frames { handler?(frame) }
            }

            if let error {
                transportLog.error("receive failed: \(String(describing: error), privacy: .public)")
                noteErrorDetail(error)
                finish(Failure.transport(from: error))
                return
            }
            if isComplete {
                finish(.hostClosed)
                return
            }
            receiveNext()
        }
    }

    private func appendAndDrain(_ data: Data) throws -> [Frame] {
        lock.lock()
        defer { lock.unlock() }
        decoder.append(data)
        var frames: [Frame] = []
        while let frame = try decoder.next() { frames.append(frame) }
        return frames
    }
}
