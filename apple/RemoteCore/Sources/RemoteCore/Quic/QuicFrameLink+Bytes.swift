import Foundation

extension QuicFrameLink {
    /// Bytes already framed by ``FrameEncoder``, as the picture's sender produces them: split back into frames so each goes where its kind belongs. `completion` runs once the last whole frame in them has been taken.
    /// Bytes that are not frames fail this send and every later one, and close the link: a decoder left at the bad header framed nothing more while each send was still reported taken.
    public func send(bytes: Data, completion: QuicSession.Completion? = nil) {
        let split = lock.withLock { () -> Result<[Frame], any Error> in
            guard var decoder = outgoingDecoder else { return .failure(Closed()) }
            // Taken out while it is appended to, like the receiving decoders: a copy left behind would share the buffer and duplicate it.
            outgoingDecoder = nil
            decoder.append(bytes)
            var frames: [Frame] = []
            do {
                while let frame = try decoder.next() { frames.append(frame) }
            } catch {
                return .failure(error)
            }
            outgoingDecoder = decoder
            return .success(frames)
        }
        switch split {
        case .failure(let error):
            completion?(error)
            // Only the send that broke the framing closes: the ones after it find the close already under way.
            if !(error is Closed) { close(reason: "unframed bytes to send") }
        case .success(let frames) where frames.isEmpty:
            completion?(nil)
        case .success(let frames):
            for (index, frame) in frames.enumerated() {
                send(frame, completion: index == frames.count - 1 ? completion : nil)
            }
        }
    }
}
