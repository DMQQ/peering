import Foundation
import os

extension ClientSession {
    /// The clipboard's own chunk lane in each direction.
    struct ClipboardExchange {
        /// Kept apart from the picture's assembler: both number frames from one, so a shared one would discard the other's partial frame.
        fileprivate var incoming = ClipboardTransfer.reassembler()
        fileprivate var lastSentFrameID: UInt32 = 0
    }

    /// One piece of a clipboard payload; a malformed piece costs the payload and nothing else.
    func handleClipboardChunk(_ frame: Frame) {
        let reassembled = lock.withLock { () -> Frame? in
            do {
                return try clipboard.incoming.ingest(frame)
            } catch {
                clientSessionLog.error(
                    "dropping a malformed clipboard chunk: \(String(describing: error), privacy: .public)"
                )
                return nil
            }
        }
        guard let reassembled else { return }
        handleClipboardContent(reassembled)
    }

    /// A whole clipboard payload, decoded leniently: a newer Mac's payload this build cannot read is ignored rather than disconnecting.
    func handleClipboardContent(_ frame: Frame) {
        guard let payload = try? MessageCodec.decode(ClipboardPayload.self, from: frame.payload) else {
            clientSessionLog.error("could not decode a clipboard payload")
            return
        }
        emit(.clipboard(payload))
    }

    /// Puts a picture on the Mac's pasteboard. Sent on the control channel, not the coalescer: it is not a gesture, and the transport's ordering keeps it ahead of later keystrokes. Larger than one message is split by ``ClipboardTransfer``.
    /// - Returns: `false` for a picture over the limit both ends carry, which nothing is sent for.
    @discardableResult
    public func pushClipboardImage(_ png: Data) -> Bool {
        guard png.count <= ClipboardLimits.maxImageBytes else { return false }
        guard isReady, let connection = connection() else { return false }
        guard let payload = try? MessageCodec.encode(RemoteCommand.pushClipboardImage(png: png)) else {
            return false
        }
        let frameID = lock.withLock { () -> UInt32 in
            clipboard.lastSentFrameID &+= 1
            return clipboard.lastSentFrameID
        }
        let frames = ClipboardTransfer.frames(kind: .command, payload: payload, frameID: frameID)
        guard !frames.isEmpty else { return false }
        for frame in frames { connection.send(frame) }
        return true
    }
}
