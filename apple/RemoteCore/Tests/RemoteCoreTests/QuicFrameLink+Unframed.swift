import Foundation

@testable import RemoteCore

extension QuicFrameLink {
    /// Bytes straight onto the stream a frame of `kind` travels on, as a newer peer's encoder would write them: `send(bytes:)` refuses what this build cannot frame.
    func sendUnframed(_ bytes: Data, onStreamOf kind: MessageKind) {
        guard let session = lock.withLock({ session }), let streamClass = QuicStreamClass.of(Frame(kind: kind)) else { return }
        _ = session.connection.send(bytes, onStream: streamClass.streamID(sentByClient: session.isClient))
        carrier.queue.async { [carrier] in carrier.flush() }
    }
}
