import Foundation

public enum AudioCodec: String, Codable, Sendable, Equatable, WireEnum {
    /// Raw 32-bit float PCM, interleaved channels. No compression: the payload is tiny at
    /// audio-typical frame sizes and it avoids a codec negotiation failure.
    case pcmFloat32
}

public struct AudioStreamConfig: Codable, Sendable, Equatable {
    public let codec: AudioCodec
    public let sampleRate: Double
    public let channelCount: Int

    public init(codec: AudioCodec, sampleRate: Double, channelCount: Int) {
        self.codec = codec
        self.sampleRate = sampleRate
        self.channelCount = channelCount
    }
}

public enum AudioWireError: Error, Equatable, Sendable {
    case truncatedHeader(have: Int, need: Int)
    case invalidSampleCount(Int)
    case invalidChannelCount(Int)
    case lengthMismatch(declared: Int, actual: Int)
}

public struct EncodedAudioFrame: Sendable, Equatable {
    public let sampleCount: Int
    public let channelCount: Int
    public let presentationTime: VideoTimestamp
    /// Interleaved Float32 samples, in sample-frame order (L0 R0 L1 R1 …).
    public let samples: Data

    public init(
        sampleCount: Int,
        channelCount: Int,
        presentationTime: VideoTimestamp,
        samples: Data
    ) {
        self.sampleCount = sampleCount
        self.channelCount = channelCount
        self.presentationTime = presentationTime
        self.samples = samples
    }

    /// sampleCount(4) + channelCount(4) + ptsValue(8) + ptsTimescale(4)
    public static let headerSize = 20

    public func encoded() -> Data {
        var out = Data(capacity: Self.headerSize + samples.count)
        out.appendBigEndian(UInt32(clamping: sampleCount))
        out.appendBigEndian(UInt32(clamping: channelCount))
        out.appendBigEndian(UInt64(bitPattern: presentationTime.value))
        out.appendBigEndian(UInt32(bitPattern: presentationTime.timescale))
        out.append(samples)
        return out
    }

    public init(decoding payload: Data) throws {
        guard payload.count >= Self.headerSize else {
            throw AudioWireError.truncatedHeader(have: payload.count, need: Self.headerSize)
        }
        let base = payload.startIndex
        let sampleCount = Int(payload.readBigEndianUInt32(at: base))
        let channelCount = Int(payload.readBigEndianUInt32(at: base + 4))
        let ptsValue = payload.readBigEndianUInt64(at: base + 8)
        let ptsTimescale = payload.readBigEndianUInt32(at: base + 16)
        let body = Data(payload[(base + Self.headerSize)...])

        guard sampleCount > 0 else {
            throw AudioWireError.invalidSampleCount(sampleCount)
        }
        // Keeps a malformed frame from driving an unbounded channel loop in the renderer.
        guard (1...32).contains(channelCount) else {
            throw AudioWireError.invalidChannelCount(channelCount)
        }
        let (sampleValues, sampleOverflow) = sampleCount.multipliedReportingOverflow(by: channelCount)
        let (declaredByteCount, byteOverflow) = sampleValues.multipliedReportingOverflow(by: MemoryLayout<Float>.size)
        guard !sampleOverflow, !byteOverflow, declaredByteCount == body.count else {
            throw AudioWireError.lengthMismatch(
                declared: sampleOverflow || byteOverflow ? .max : declaredByteCount,
                actual: body.count
            )
        }

        self.init(
            sampleCount: sampleCount,
            channelCount: channelCount,
            presentationTime: VideoTimestamp(
                value: Int64(bitPattern: ptsValue),
                timescale: Int32(bitPattern: ptsTimescale)
            ),
            samples: body
        )
    }
}
