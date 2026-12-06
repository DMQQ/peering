import CoreMedia
import Foundation
import RemoteCore
import os
import VideoToolbox

extension VideoEncoder {
    // MARK: - Sizing

/// Shared so size-change checks use the session terms: comparing a real odd width against the rounded one would report a change every frame and rebuild forever.
    static func encodedSize(for pixelSize: CGSize) -> CGSize {
        CGSize(
            width: max(2, Int(pixelSize.width.rounded(.down)) & ~1),
            height: max(2, Int(pixelSize.height.rounded(.down)) & ~1)
        )
    }

    // MARK: - Properties

    /// The peak limit is what shapes a scroll's burst: with only an average, the burst overflows the link and arrives as stutter. Accepted by both codecs under low-latency rate control; Quality, ConstantBitRate and MaxFrameDelayCount are not.
    static func setRate(_ session: VTCompressionSession, bitsPerSecond: Int) {
        Self.set(session, kVTCompressionPropertyKey_AverageBitRate, NSNumber(value: bitsPerSecond))
        let peak = StreamShaping.peakBytesPerSecond(averageBitsPerSecond: bitsPerSecond)
        Self.set(session, kVTCompressionPropertyKey_DataRateLimits, [NSNumber(value: peak), NSNumber(value: 1)] as CFArray)
    }

    @discardableResult
    static func set(_ session: VTCompressionSession, _ key: CFString, _ value: CFTypeRef) -> Bool {
        let status = VTSessionSetProperty(session, key: key, value: value)
        if status != noErr {
// A rejected property is not fatal but a default differing from what the pipeline believes is a latency bug with no other symptom.
            encoderLog.fault("could not set \(String(key), privacy: .public): VideoToolbox error \(status)")
        }
        return status == noErr
    }

/// About 0.12 bits per pixel per frame for screen content, clamped to 4 Mbps (text shimmers below) and 80 Mbps (a 5K picture at 60 fps needs most of that to stay clean in motion).
    static func defaultBitRate(pixelSize: CGSize, frameRate: Int) -> Int {
// Scales with frame rate: a budget set too low arrives as a lower frame rate, since the encoder drops frames rather than lowering quality.
        let raw = Double(pixelSize.width * pixelSize.height) * 0.12 * Double(frameRate)
        return Int(min(max(raw, 4_000_000), 80_000_000))
    }
}
