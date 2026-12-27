import CryptoKit
import Crypto
import Foundation
import Network
import Security
import os

extension ClientSession {
    func handleVideoFrame(_ frame: Frame) {
        // A payload too large for one control frame arrives in chunks. One level only: a chunk of a chunk is refused.
        if frame.kind == .videoChunk {
            let reassembled = lock.withLock { () -> Frame? in
                do {
                    return try picture.ingest(frame)
                } catch {
                    clientSessionLog.error("dropping a malformed video chunk: \(String(describing: error), privacy: .public)")
                    return nil
                }
            }
            guard let reassembled else { return }
            handleVideoFrame(reassembled)
            return
        }

        switch frame.kind {
        case .videoConfig:
            notePictureArrived()
            guard let config = try? MessageCodec.decode(VideoStreamConfig.self, from: frame.payload) else {
                clientSessionLog.error("could not decode a video config")
                return
            }
            lock.withLock { picture.described() }
            emit(.video(.config(config)))

        case .videoFrame:
            notePictureArrived()
            do {
                emit(.video(.frame(try EncodedVideoFrame(decoding: frame.payload))))
            } catch {
                clientSessionLog.error("dropping a malformed video frame: \(String(describing: error), privacy: .public)")
            }

        case .error:
            let payload = try? MessageCodec.decode(ErrorPayload.self, from: frame.payload)
            emit(.video(.ended(payload?.message ?? "the Mac reported an error")))

        case .audioConfig:
            if let config = try? MessageCodec.decode(AudioStreamConfig.self, from: frame.payload) {
                emit(.audio(.config(config)))
            } else {
                clientSessionLog.error("could not decode an audio config, so this stream has no sound")
            }

        case .audioFrame:
            if let frame_decoded = try? EncodedAudioFrame(decoding: frame.payload) {
                emit(.audio(.frame(frame_decoded)))
            } else {
                clientSessionLog.error("dropping a malformed audio frame")
            }

        default:
            break
        }
    }
}
