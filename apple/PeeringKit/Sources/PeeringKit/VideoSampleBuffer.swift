import CoreMedia
import Foundation
import RemoteCore

/// The attachments decide whether the picture plays at all; they live here so `PeeringPolicyTests` can assert them without an app bundle.
public enum VideoSampleBuffer {
    /// `decodeTimeStamp = .invalid` is correct: the host encodes with `AllowFrameReordering` false,
    /// so presentation order is decode order and there is no second timestamp to supply.
    public static func make(
        _ frame: EncodedVideoFrame,
        format: CMVideoFormatDescription
    ) -> CMSampleBuffer? {
        let length = frame.data.count
        guard length > 0 else { return nil }

        // A block buffer owning its own memory, then a copy in: pointing at the frame's bytes would
        // need the `Data` to outlive the sample buffer, and the caller drops it on return.
        var blockBuffer: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: length,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: length,
            flags: 0,
            blockBufferOut: &blockBuffer
        ) == kCMBlockBufferNoErr, let blockBuffer else {
            return nil
        }

        let copied = frame.data.withUnsafeBytes { raw -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(
                with: base,
                blockBuffer: blockBuffer,
                offsetIntoDestination: 0,
                dataLength: length
            )
        }
        guard copied == kCMBlockBufferNoErr else { return nil }

        var timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: Self.time(from: frame.presentationTime),
            decodeTimeStamp: .invalid
        )
        var sampleSize = length
        var sampleBuffer: CMSampleBuffer?

        guard CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: blockBuffer,
            formatDescription: format,
            sampleCount: 1,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &sampleSize,
            sampleBufferOut: &sampleBuffer
        ) == noErr, let sampleBuffer else {
            return nil
        }

        // Sample-level attachments: set on the buffer-level bearer they are silently ignored.
        // Without DisplayImmediately the renderer holds frames until its queue fills and drops
        // P-frames; without NotSync/DependsOnOthers only keyframes display.
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0,
           let rawDict = CFArrayGetValueAtIndex(attachments, 0) {
            let dict = Unmanaged<CFMutableDictionary>.fromOpaque(rawDict).takeUnretainedValue()
            let isKeyframe = frame.isKeyframe
            func set(_ key: CFString, _ value: CFBoolean) {
                CFDictionarySetValue(
                    dict,
                    Unmanaged.passUnretained(key).toOpaque(),
                    Unmanaged.passUnretained(value).toOpaque()
                )
            }
            set(kCMSampleAttachmentKey_DisplayImmediately, kCFBooleanTrue)
            set(kCMSampleAttachmentKey_NotSync,            isKeyframe ? kCFBooleanFalse : kCFBooleanTrue)
            set(kCMSampleAttachmentKey_DependsOnOthers,    isKeyframe ? kCFBooleanFalse : kCFBooleanTrue)
        }

        return sampleBuffer
    }

    private static func time(from timestamp: VideoTimestamp) -> CMTime {
        // A zero timescale off the network is invalid to CoreMedia; 600 is the usual H.264 one.
        let timescale = timestamp.timescale > 0 ? timestamp.timescale : 600
        return CMTime(value: timestamp.value, timescale: CMTimeScale(timescale))
    }
}
