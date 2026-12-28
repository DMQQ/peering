import AVFoundation
import CoreMedia
import Foundation
import RemoteCore
import os

/// The Mac's sound, from the capture to the wire.
extension VideoCoordinator {
    /// Every audio buffer the pipeline captures. ScreenCaptureKit may supply interleaved or planar PCM; the wire carries interleaved Float32.
    func deliverAudio(_ sampleBuffer: CMSampleBuffer) {
        // Capture keeps running: changing a live stream's audio means reconfiguring it.
        guard streamer.isAudioEnabled else { return }
        let first = audioProgress.withLock { progress -> Bool in
            progress.received += 1
            return progress.received == 1
        }
        if first { coordinatorLog.notice("sound from the Mac: the first audio buffer arrived from the capture") }
        guard let prepared = Self.prepareAudio(sampleBuffer) else {
            if audioProgress.withLock({ progress -> Bool in
                progress.rejected += 1
                return progress.rejected == 1
            }) { coordinatorLog.error("sound from the Mac: an audio buffer was rejected (format not float32 PCM or unreadable)") }
            return
        }
        let configChanged = lock.withLock { () -> Bool in
            guard currentAudioConfig != prepared.config else { return false }
            currentAudioConfig = prepared.config
            return true
        }
        if configChanged {
            coordinatorLog.notice("sound from the Mac: sending the stream description, \(Int(prepared.config.sampleRate)) Hz, \(prepared.config.channelCount) channels")
            streamer.sendAudioConfig(prepared.config)
        }
        streamer.sendAudioFrame(prepared.frame)
    }

    static func prepareAudio(
        _ sampleBuffer: CMSampleBuffer
    ) -> (config: AudioStreamConfig, frame: EncodedAudioFrame)? {
        let sampleCount = CMSampleBufferGetNumSamples(sampleBuffer)
        guard sampleCount > 0,
              sampleCount <= Int(Int32.max),
              let description = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPointer = CMAudioFormatDescriptionGetStreamBasicDescription(description)
        else { return nil }

        let asbd = asbdPointer.pointee
        let channelCount = Int(asbd.mChannelsPerFrame)
        guard asbd.mFormatID == kAudioFormatLinearPCM,
              asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              asbd.mBitsPerChannel == 32,
              asbd.mSampleRate.isFinite,
              (8_000...384_000).contains(asbd.mSampleRate),
              (1...32).contains(channelCount),
              let format = AVAudioFormat(streamDescription: asbdPointer),
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleCount)),
              let samples = interleavedSamples(of: sampleBuffer, through: pcm, sampleCount: sampleCount, channelCount: channelCount)
        else { return nil }

        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard timestamp.isValid, timestamp.timescale > 0 else { return nil }
        let config = AudioStreamConfig(
            codec: .pcmFloat32,
            sampleRate: asbd.mSampleRate,
            channelCount: channelCount
        )
        let frame = EncodedAudioFrame(
            sampleCount: sampleCount,
            channelCount: channelCount,
            presentationTime: VideoTimestamp(value: timestamp.value, timescale: timestamp.timescale),
            samples: samples
        )
        return (config, frame)
    }

    /// The buffer's samples as interleaved little-endian Float32, copied out through `pcm`.
    private static func interleavedSamples(
        of sampleBuffer: CMSampleBuffer, through pcm: AVAudioPCMBuffer, sampleCount: Int, channelCount: Int
    ) -> Data? {
        // Before the copy: the buffer list's size follows `frameLength`, and copying into zero bytes fails with -12731 (the phone heard nothing).
        pcm.frameLength = AVAudioFrameCount(sampleCount)
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(sampleCount),
            into: pcm.mutableAudioBufferList
        ) == noErr else { return nil }

        guard let channels = pcm.floatChannelData else { return nil }
        let stride = pcm.stride
        var samples = Data(capacity: sampleCount * channelCount * MemoryLayout<Float>.size)
        for frameIndex in 0..<sampleCount {
            for channelIndex in 0..<channelCount {
                let sample = channels[channelIndex][frameIndex * stride]
                var littleEndian = sample.bitPattern.littleEndian
                withUnsafeBytes(of: &littleEndian) { samples.append(contentsOf: $0) }
            }
        }
        return samples
    }
}
