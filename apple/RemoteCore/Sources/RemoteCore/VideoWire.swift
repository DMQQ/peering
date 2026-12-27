import Foundation

public enum VideoCodec: String, Codable, Sendable, Equatable, CaseIterable, WireEnum {
    case h264
    case hevc
}

extension VideoCodec {
    /// The codec to stream to a client: the host's own choice, unless the client listed what it decodes and left that out.
    /// Without a list the client is one that decodes both. A list naming no codec this host knows gets H.264, which every decoder reads.
    public static func negotiated(preferred: VideoCodec, declared: [String]?) -> VideoCodec {
        guard let declared, !declared.isEmpty else { return preferred }
        let known = declared.compactMap { VideoCodec(rawValue: $0.lowercased()) }
        if known.contains(preferred) { return preferred }
        return known.first ?? .h264
    }
}

/// The parameter sets are not in the frame data: VideoToolbox emits them in the format description
/// attached to the sample buffer, and in AVCC they stay out of band, which is where
/// `CMVideoFormatDescriptionCreateFromH264ParameterSets` wants them on the client.
public struct VideoStreamConfig: Codable, Sendable, Equatable {
    /// Not implied by the encoded format: two windows, or a window and a
    /// mosaic, can have byte-identical parameter sets and dimensions.
    public let sourceID: String
    public let codec: VideoCodec
    /// Encoded dimensions in pixels, not points: a 1512×982pt Retina display is 3024×1964 pixels,
    /// and the client needs the pixel figure to size its layer.
    public let pixelWidth: Int
    public let pixelHeight: Int
    /// SPS and PPS for H.264; VPS, SPS and PPS for HEVC, in that order.
    public let parameterSets: [Data]

    public init(
        sourceID: String,
        codec: VideoCodec,
        pixelWidth: Int,
        pixelHeight: Int,
        parameterSets: [Data]
    ) {
        self.sourceID = sourceID
        self.codec = codec
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.parameterSets = parameterSets
    }

    /// A delta frame's empty list is not a description: treating it as one would erase the
    /// parameter sets a client joining mid-stream depends on. An unchanged description is not
    /// re-sent, since receiving one makes a client rebuild its decoder.
    public static func updated(
        from previous: VideoStreamConfig?,
        sourceID: String,
        codec: VideoCodec,
        pixelWidth: Int,
        pixelHeight: Int,
        parameterSets: [Data]
    ) -> VideoStreamConfig? {
        guard !parameterSets.isEmpty else { return nil }
        let candidate = VideoStreamConfig(
            sourceID: sourceID,
            codec: codec,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            parameterSets: parameterSets
        )
        return candidate == previous ? nil : candidate
    }
}

/// Not `CMTime`, which would pull CoreMedia into a module the iOS and macOS targets share.
public struct VideoTimestamp: Codable, Sendable, Equatable {
    public let value: Int64
    public let timescale: Int32

    public init(value: Int64, timescale: Int32) {
        self.value = value
        self.timescale = timescale
    }

    public var seconds: Double {
        // Arrives off the network: a malformed zero timescale must not crash.
        timescale == 0 ? 0 : Double(value) / Double(timescale)
    }
}

/// AVCC rather than Annex-B because that is what VideoToolbox emits and what
/// `CMVideoFormatDescriptionCreateFromH264ParameterSets` and `CMSampleBufferCreateReady` expect on
/// the client.
public struct EncodedVideoFrame: Sendable, Equatable {
    public let isKeyframe: Bool
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let presentationTime: VideoTimestamp
    public let data: Data

    public init(
        isKeyframe: Bool,
        pixelWidth: Int,
        pixelHeight: Int,
        presentationTime: VideoTimestamp,
        data: Data
    ) {
        self.isKeyframe = isKeyframe
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.presentationTime = presentationTime
        self.data = data
    }
}

public enum VideoWireError: Error, Equatable, Sendable {
    case truncatedHeader(have: Int, need: Int)
    /// Worth failing on rather than trusting the outer frame length: a short read here hands a
    /// truncated picture to the decoder, which fails much later and less clearly.
    case lengthMismatch(declared: Int, actual: Int)
}

extension EncodedVideoFrame {
    /// flags(1) + width(4) + height(4) + ptsValue(8) + ptsTimescale(4) + dataLength(4)
    public static let headerSize = 25

    private enum Flag {
        static let keyframe: UInt8 = 1 << 0
    }

    public func encoded() -> Data {
        var out = Data(capacity: Self.headerSize + data.count)
        out.append(isKeyframe ? Flag.keyframe : 0)
        out.appendBigEndian(UInt32(clamping: pixelWidth))
        out.appendBigEndian(UInt32(clamping: pixelHeight))
        out.appendBigEndian(UInt64(bitPattern: presentationTime.value))
        out.appendBigEndian(UInt32(bitPattern: presentationTime.timescale))
        out.appendBigEndian(UInt32(clamping: data.count))
        out.append(data)
        return out
    }

    public init(decoding payload: Data) throws {
        guard payload.count >= Self.headerSize else {
            throw VideoWireError.truncatedHeader(have: payload.count, need: Self.headerSize)
        }

        // `payload` is a slice, so offsets are relative to `startIndex`.
        let base = payload.startIndex
        let flags = payload[base]
        let width = payload.readBigEndianUInt32(at: base + 1)
        let height = payload.readBigEndianUInt32(at: base + 5)
        let ptsValue = payload.readBigEndianUInt64(at: base + 9)
        let ptsTimescale = payload.readBigEndianUInt32(at: base + 17)
        let declaredLength = payload.readBigEndianUInt32(at: base + 21)

        let body = payload[(base + Self.headerSize)...]
        guard Int(declaredLength) == body.count else {
            throw VideoWireError.lengthMismatch(declared: Int(declaredLength), actual: body.count)
        }

        self.init(
            isKeyframe: flags & Flag.keyframe != 0,
            pixelWidth: Int(width),
            pixelHeight: Int(height),
            presentationTime: VideoTimestamp(
                value: Int64(bitPattern: ptsValue),
                timescale: Int32(bitPattern: ptsTimescale)
            ),
            data: Data(body)
        )
    }
}

extension Data {
    mutating func appendBigEndian(_ value: UInt32) {
        append(UInt8(truncatingIfNeeded: value >> 24))
        append(UInt8(truncatingIfNeeded: value >> 16))
        append(UInt8(truncatingIfNeeded: value >> 8))
        append(UInt8(truncatingIfNeeded: value))
    }

    mutating func appendBigEndian(_ value: UInt64) {
        for shift in stride(from: 56, through: 0, by: -8) {
            append(UInt8(truncatingIfNeeded: value >> UInt64(shift)))
        }
    }

    func readBigEndianUInt32(at index: Index) -> UInt32 {
        var value: UInt32 = 0
        for offset in 0..<4 {
            value = (value << 8) | UInt32(self[index + offset])
        }
        return value
    }

    func readBigEndianUInt64(at index: Index) -> UInt64 {
        var value: UInt64 = 0
        for offset in 0..<8 {
            value = (value << 8) | UInt64(self[index + offset])
        }
        return value
    }
}

/// Video frames are droppable where commands are not: a stale picture sent late is worse than none.
public enum VideoDropPolicy {
    public static func superseded(
        _ waiting: EncodedVideoFrame,
        by arriving: EncodedVideoFrame
    ) -> EncodedVideoFrame {
        // Only a keyframe can start a decoder from nothing, so one is never dropped for a delta.
        if arriving.isKeyframe { return arriving }
        if waiting.isKeyframe { return waiting }

        return arriving
    }
}
